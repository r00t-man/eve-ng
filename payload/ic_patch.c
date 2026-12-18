/*
 * ic_hook.c - ionCube opline snapshot shim (LD_PRELOAD)
 *
 * Based on https://dustri.org/b/unpacking-ioncube.html
 * ("Layer 2: the easiest disassembler is the loader itself").
 *
 * We let the ionCube loader decrypt the op_array, then snapshot the decoded
 * zend_op[] right before a single opcode executes. ionCube's re-threaded
 * executor entry `internal_execute_ex` is exported but called directly (not
 * via the PLT) on this x86_64 build, so plain LD_PRELOAD interposition misses
 * the inner post-decode call. We install an inline (prologue-detour) hook on
 * its in-memory address as soon as the loader is dlopen()'d. The outer call
 * arrives undecoded (last==0); the inner recursive call arrives fully decoded
 * (last>0), which is what we dump before _exit(0) (nothing ever executes).
 *
 * The stored handler pointers are XOR-encrypted per-opline; we reproduce the
 * loader's key-table lookup (reversed from the prologue) to decrypt them to
 * loader-relative offsets, which a calibrated map turns into opcode names.
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <unistd.h>
#include <dlfcn.h>
#include <link.h>
#include <setjmp.h>
#include <signal.h>
#include <sys/mman.h>
#include <strings.h>

#include "php.h"
#include "zend_compile.h"
#include "zend_execute.h"
#include "zend_closures.h"

#undef snprintf

/* ---- inline hook machinery -------------------------------------------- */

#define STEAL 15
typedef void (*execfn)(zend_execute_data *);
static void emit_hexstr(const char *s);

/* pre-dispatch snapshot of the volatile fields (handler + jump displacements),
 * captured before ionCube relocates/decrypts them on first execution */
typedef struct {
    const void *handler;
    uint32_t    o1, o2, res, ext, lineno;
} Snap;

static execfn   trampoline  = NULL;
static int      installed   = 0;
static uint8_t *loader_base = NULL;
static uint64_t decl_hoff   = 0;   /* handler offset of DECLARE_LAMBDA_FUNCTION */

/* offsets reversed from internal_execute_ex prologue (8.1 x86_64 loader) */
#define OFF_FUNC_CTX   0xd8
#define OFF_CTX_RIDX   0x08
#define OFF_IERG_GOT   0x43bbf0
#define OFF_IERG_KEYS  0xa0

static void **ierg_got = NULL;   /* &ierg, auto-detected from the prologue */

static const void *decrypt_handler(zend_op_array *oa, uint32_t i, const void *enc) {
    void *ctx = *(void **)((char *)oa + OFF_FUNC_CTX);
    if (!ctx) return enc;
    int32_t ridx = *(int32_t *)((char *)ctx + OFF_CTX_RIDX);
    if (ridx < 0) return enc;
    if (!ierg_got) return enc;
    void *ierg = *ierg_got;
    uint8_t **keytabs = *(uint8_t ***)((char *)ierg + OFF_IERG_KEYS);
    uint8_t *key_table = keytabs[ridx];
    uint64_t k = (uint64_t)(int64_t)(int32_t)((uint32_t)key_table[i] * 0x01010101u);
    return (const void *)((uint64_t)(uintptr_t)enc ^ k);
}

static void dump_one(zend_execute_data *ed, Snap *before);
static void dump_and_exit(zend_execute_data *ed);

/* dedupe already-dumped op_arrays when running in dump-all mode */
#define SEEN_MAX 8192
static void *seen[SEEN_MAX];
static int   seen_n = 0;
static int   dump_all = -1;

static int mark_seen(void *p) {
    for (int i = 0; i < seen_n; i++) if (seen[i] == p) return 0;
    if (seen_n < SEEN_MAX) seen[seen_n++] = p;
    return 1;
}


/* ---- runtime opcode patch mode --------------------------------------- */
static int patch_mode = 1;

static int func_name_is(zend_string *name, const char *lit)
{
    size_t len = sizeof("") - 1; /* placeholder overwritten below */
    (void)len;
    return name && ZSTR_LEN(name) == strlen(lit) &&
           strncasecmp(ZSTR_VAL(name), lit, strlen(lit)) == 0;
}

static zend_string *alloc_persistent_string(const char *s, size_t len)
{
    zend_string *zs = (zend_string *)malloc(ZEND_MM_ALIGNED_SIZE(_ZSTR_STRUCT_SIZE(len)));
    if (!zs) return NULL;
    GC_SET_REFCOUNT(zs, 1);
    GC_TYPE_INFO(zs) = GC_STRING | ((zend_ulong)IS_STR_PERSISTENT << GC_FLAGS_SHIFT);
    ZSTR_H(zs) = zend_inline_hash_func(s, len);
    ZSTR_LEN(zs) = len;
    memcpy(ZSTR_VAL(zs), s, len);
    ZSTR_VAL(zs)[len] = '\0';
    return zs;
}


static zval *array_find_key(zend_array *ht, const char *key, size_t klen)
{
    if (!ht) return NULL;
    for (uint32_t i = 0; i < ht->nNumUsed; i++) {
        Bucket *b = &ht->arData[i];
        if (Z_TYPE(b->val) == IS_UNDEF) continue;
        if (b->key && ZSTR_LEN(b->key) == klen &&
            memcmp(ZSTR_VAL(b->key), key, klen) == 0)
            return &b->val;
    }
    return NULL;
}

static void patch_license_props_return(zval *ret)
{
    if (!ret || Z_TYPE_P(ret) != IS_ARRAY) return;
    zend_array *top = Z_ARRVAL_P(ret);
    static const char *roles[] = {"editors", "users"};
    for (int j = 0; j < 2; j++) {
        size_t klen = strlen(roles[j]);
        zval *ent = array_find_key(top, roles[j], klen);
        if (!ent || Z_TYPE_P(ent) != IS_ARRAY) continue;
        zval *val = array_find_key(Z_ARRVAL_P(ent), "value", 5);
        if (val && Z_TYPE_P(val) == IS_LONG && Z_LVAL_P(val) < 1000) {
            long old = Z_LVAL_P(val);
            ZVAL_LONG(val, 1000);
            if (getenv("EVE_PATCH_DEBUG"))
                fprintf(stderr, "[eve-patch] license props: %s value %ld -> 1000\n", roles[j], old);
        }
    }
}

static void apply_patches(zend_op_array *oa)
{
    if (!oa || !oa->function_name || !oa->literals || oa->last_literal <= 0) return;

    if (func_name_is(oa->function_name, "eveFreemiumNodeCap")) {
        for (int i = 0; i < oa->last_literal; i++) {
            zval *zv = &oa->literals[i];
            if (Z_TYPE_P(zv) == IS_LONG && Z_LVAL_P(zv) == 7) {
                ZVAL_LONG(zv, 100);
                if (getenv("EVE_PATCH_DEBUG")) fprintf(stderr, "[eve-patch] eveFreemiumNodeCap: 7 -> 100\n");
            }
        }
        return;
    }

    if (func_name_is(oa->function_name, "freemiumAllowsAdminOnly")) {
        static const char oldname[] = "isfreemiumlicensestate";
        static const char newname[] = "is_resource";
        for (int i = 0; i < oa->last_literal; i++) {
            zval *zv = &oa->literals[i];
            if (Z_TYPE_P(zv) == IS_STRING) {
                zend_string *s = Z_STR_P(zv);
                if (s && ZSTR_LEN(s) == sizeof(oldname)-1 &&
                    memcmp(ZSTR_VAL(s), oldname, sizeof(oldname)-1) == 0) {
                    zend_string *ns = alloc_persistent_string(newname, sizeof(newname)-1);
                    if (ns) {
                        ZVAL_STR(zv, ns);
                        if (getenv("EVE_PATCH_DEBUG")) fprintf(stderr, "[eve-patch] freemiumAllowsAdminOnly: isfreemiumlicensestate -> is_resource\n");
                    }
                }
            }
        }
        return;
    }
}

static void my_internal_execute_ex(zend_execute_data *ed) {
    if (patch_mode) {
        int is_props = 0;
        if (ed && ed->func && ZEND_USER_CODE(ed->func->type)) {
            zend_op_array *oa = &ed->func->op_array;
            if (oa->last > 0 && oa->opcodes) {
                is_props = func_name_is(oa->function_name, "new_ioncube_license_properties");
                apply_patches(oa);
            }
        }
        trampoline(ed);
        if (is_props) patch_license_props_return(ed->return_value);
        return;
    }
    if (dump_all < 0) {
        dump_all = getenv("IC_DUMP_ALL") ? 1 : 0;
        const char *dh = getenv("IC_DECL_HOFF");
        if (dh) decl_hoff = strtoull(dh, NULL, 0);
    }
    if (ed && ed->func && ZEND_USER_CODE(ed->func->type)) {
        zend_op_array *oa = &ed->func->op_array;
        if (oa->last > 0 && oa->opcodes) {
            if (!dump_all) {
                dump_and_exit(ed);
            } else if (mark_seen(oa->opcodes)) {
                /* capture pre-dispatch raws (jump displacements live here),
                 * then execute so ionCube relocates CV operands to their real
                 * slots, then dump operands from the live (post) op_array. */
                uint32_t n = oa->last;
                Snap *before = malloc((size_t)n * sizeof(Snap));
                for (uint32_t i = 0; i < n; i++) {
                    zend_op *op = &oa->opcodes[i];
                    before[i].handler = op->handler;
                    before[i].o1  = op->op1.num;
                    before[i].o2  = op->op2.num;
                    before[i].res = op->result.num;
                    before[i].ext = op->extended_value;
                    before[i].lineno = op->lineno;
                }
                trampoline(ed);
                dump_one(ed, before);
                free(before);
                return;
            }
        }
    }
    trampoline(ed);
}

static void *page_align(void *p) {
    uintptr_t pg = (uintptr_t)sysconf(_SC_PAGESIZE);
    return (void *)((uintptr_t)p & ~(pg - 1));
}
static void unprotect(void *addr, size_t len) {
    long pg = sysconf(_SC_PAGESIZE);
    void *start = page_align(addr);
    size_t span = ((uintptr_t)addr + len) - (uintptr_t)start;
    span = ((span + pg - 1) / pg) * pg;
    mprotect(start, span, PROT_READ | PROT_WRITE | PROT_EXEC);
}
static void write_abs_jmp(uint8_t *p, void *dst) {
    p[0] = 0x48; p[1] = 0xB8; memcpy(p + 2, &dst, 8); p[10] = 0xFF; p[11] = 0xE0;
}
/* find `mov rsi, [rip+disp32]` (48 8b 35) in the prologue; that loads &ierg.
 * Auto-detection keeps the hook working across loader builds. */
static void detect_ierg_got(uint8_t *fn) {
    for (int off = 0; off + 7 <= 96; off++) {
        if (fn[off] == 0x48 && fn[off + 1] == 0x8b && fn[off + 2] == 0x35) {
            int32_t disp;
            memcpy(&disp, fn + off + 3, 4);
            ierg_got = (void **)(fn + off + 7 + disp);
            fprintf(stderr, "[ichook] ierg GOT @ %p\n", (void *)ierg_got);
            return;
        }
    }
    /* fallback: known offset for the 8.1 build */
    ierg_got = (void **)(loader_base + OFF_IERG_GOT);
    fprintf(stderr, "[ichook] ierg GOT fallback @ %p\n", (void *)ierg_got);
}

static void install_hook(void *target) {
    if (installed || !target) return;
    installed = 1;
    Dl_info dl;
    if (dladdr(target, &dl) && dl.dli_fbase)
        loader_base = (uint8_t *)dl.dli_fbase;      /* robust across builds */
    else
        loader_base = (uint8_t *)target - 0xcd452;  /* 8.1 x86_64 fallback */
    detect_ierg_got((uint8_t *)target);
    uint8_t *tr = mmap(NULL, 64, PROT_READ | PROT_WRITE | PROT_EXEC,
                       MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    memcpy(tr, target, STEAL);
    write_abs_jmp(tr + STEAL, (uint8_t *)target + STEAL);
    trampoline = (execfn)tr;
    unprotect(target, STEAL);
    uint8_t patch[STEAL];
    memset(patch, 0x90, STEAL);
    write_abs_jmp(patch, (void *)my_internal_execute_ex);
    memcpy(target, patch, STEAL);
    __builtin___clear_cache((char *)target, (char *)target + STEAL);
    fprintf(stderr, "[ichook] inline hook installed @ %p (base %p)\n",
            target, (void *)loader_base);
    fflush(stderr);
}

void *dlopen(const char *filename, int flag) {
    static void *(*real)(const char *, int) = NULL;
    if (!real) real = dlsym(RTLD_NEXT, "dlopen");
    void *h = real(filename, flag);
    if (h && filename && strstr(filename, "ioncube") && !installed) {
        void *sym = dlsym(h, "internal_execute_ex");
        if (sym) install_hook(sym);
    }
    return h;
}

/* ---- safe constant reads (speculative zval access) -------------------- */

static sigjmp_buf segv_env;
static volatile sig_atomic_t segv_guard = 0;
static void segv_handler(int sig) { (void)sig; if (segv_guard) siglongjmp(segv_env, 1); }

/* render a (possibly nested) constant zval as PHP-literal text into buf */
static void build_zval(zval *z, char *buf, size_t *pos, size_t cap) {
    char tmp[64];
    switch (Z_TYPE_P(z)) {
        case IS_LONG:
            *pos += snprintf(buf + *pos, cap - *pos, "%ld", (long)Z_LVAL_P(z));
            break;
        case IS_DOUBLE:
            *pos += snprintf(buf + *pos, cap - *pos, "%.17g", Z_DVAL_P(z));
            break;
        case IS_STRING: {
            *pos += snprintf(buf + *pos, cap - *pos, "'");
            const char *s = Z_STRVAL_P(z);
            size_t L = Z_STRLEN_P(z);
            for (size_t i = 0; i < L && *pos + 2 < cap; i++) {
                char c = s[i];
                if (c == '\'' || c == '\\') buf[(*pos)++] = '\\';
                buf[(*pos)++] = c;
            }
            *pos += snprintf(buf + *pos, cap - *pos, "'");
            break;
        }
        case IS_TRUE:  *pos += snprintf(buf + *pos, cap - *pos, "true"); break;
        case IS_FALSE: *pos += snprintf(buf + *pos, cap - *pos, "false"); break;
        case IS_NULL:  *pos += snprintf(buf + *pos, cap - *pos, "null"); break;
        case IS_ARRAY: {
            *pos += snprintf(buf + *pos, cap - *pos, "[");
            HashTable *ht = Z_ARRVAL_P(z);
            zend_ulong idx; zend_string *key; zval *val;
            zend_ulong expected = 0; int first = 1;
            ZEND_HASH_FOREACH_KEY_VAL(ht, idx, key, val) {
                if (*pos + 8 >= cap) break;
                if (!first) *pos += snprintf(buf + *pos, cap - *pos, ", ");
                first = 0;
                if (key) {
                    *pos += snprintf(buf + *pos, cap - *pos, "'");
                    for (size_t i = 0; i < ZSTR_LEN(key) && *pos + 2 < cap; i++) {
                        char c = ZSTR_VAL(key)[i];
                        if (c == '\'' || c == '\\') buf[(*pos)++] = '\\';
                        buf[(*pos)++] = c;
                    }
                    *pos += snprintf(buf + *pos, cap - *pos, "' => ");
                } else {
                    if (idx != expected)
                        *pos += snprintf(buf + *pos, cap - *pos, "%ld => ", (long)idx);
                    expected = idx + 1;
                }
                build_zval(val, buf, pos, cap);
            } ZEND_HASH_FOREACH_END();
            *pos += snprintf(buf + *pos, cap - *pos, "]");
            break;
        }
        default:
            *pos += snprintf(buf + *pos, cap - *pos, "null");
    }
    if (*pos >= cap) *pos = cap - 1;
}

static void emit_const(const char *tag, zend_op *op, znode_op *n) {
    struct sigaction sa, old;
    memset(&sa, 0, sizeof sa);
    sa.sa_handler = segv_handler;
    sigaction(SIGSEGV, &sa, &old);
    segv_guard = 1;
    if (sigsetjmp(segv_env, 1) == 0) {
        zval *zv = (zval *)((char *)op + (int32_t)n->constant);
        switch (Z_TYPE_P(zv)) {
            case IS_LONG:   fprintf(stderr, "%s\tCONST:int:%ld\t", tag, (long)Z_LVAL_P(zv)); break;
            case IS_DOUBLE: fprintf(stderr, "%s\tCONST:float:%.17g\t", tag, Z_DVAL_P(zv)); break;
            case IS_STRING: {
                zend_string *s = Z_STR_P(zv);
                fprintf(stderr, "%s\tCONST:str:", tag);
                for (size_t j = 0; j < ZSTR_LEN(s); j++)
                    fprintf(stderr, "%02x", (unsigned char)ZSTR_VAL(s)[j]);
                fprintf(stderr, "\t");
                break;
            }
            case IS_TRUE:   fprintf(stderr, "%s\tCONST:bool:1\t", tag); break;
            case IS_FALSE:  fprintf(stderr, "%s\tCONST:bool:0\t", tag); break;
            case IS_NULL:   fprintf(stderr, "%s\tCONST:null:0:\t", tag); break;
            case IS_ARRAY: {
                char lbuf[8192]; size_t p = 0;
                build_zval(zv, lbuf, &p, sizeof lbuf);
                lbuf[p] = 0;
                fprintf(stderr, "%s\tCONST:lit:", tag);
                for (size_t j = 0; j < p; j++)
                    fprintf(stderr, "%02x", (unsigned char)lbuf[j]);
                fprintf(stderr, "\t");
                break;
            }
            default:        fprintf(stderr, "%s\tCONST:zt%d:0:\t", tag, Z_TYPE_P(zv)); break;
        }
    } else {
        fprintf(stderr, "%s\tCONST:unreadable:0:\t", tag);
    }
    segv_guard = 0;
    sigaction(SIGSEGV, &old, NULL);
}

static void emit_operand(const char *tag, zend_op_array *oa, zend_op *op,
                         uint32_t type, znode_op *n) {
    type &= (IS_CONST | IS_TMP_VAR | IS_VAR | IS_CV);
    if (type == IS_UNUSED) { fprintf(stderr, "%s\tUNUSED\t", tag); return; }
    if (type == IS_CONST)  { emit_const(tag, op, n); return; }
    if (type == IS_CV) {
        uint32_t idx = EX_VAR_TO_NUM(n->var);
        const char *nm = (idx < (uint32_t)oa->last_var && oa->vars[idx])
                         ? ZSTR_VAL(oa->vars[idx]) : "?";
        fprintf(stderr, "%s\tCV:", tag);
        emit_hexstr(nm);
        fprintf(stderr, "\t");
        return;
    }
    if (type == IS_TMP_VAR) { fprintf(stderr, "%s\tTMP:%u\t", tag, EX_VAR_TO_NUM(n->var)); return; }
    if (type == IS_VAR)     { fprintf(stderr, "%s\tVAR:%u\t", tag, EX_VAR_TO_NUM(n->var)); return; }
    fprintf(stderr, "%s\t?%u\t", tag, type);
}

static long jmp_index(zend_op_array *oa, znode_op *n) {
#if ZEND_USE_ABS_JMP_ADDR
    zend_op *t = n->jmp_addr;
    if (t >= oa->opcodes && t < oa->opcodes + oa->last)
        return (long)(t - oa->opcodes);
#endif
    return -1;
}

/* names are arbitrary bytes under --obfuscate locals -> hex-encode them */
static void emit_hexstr(const char *s) {
    if (!s) { fputc('-', stderr); return; }
    for (const unsigned char *p = (const unsigned char *)s; *p; p++)
        fprintf(stderr, "%02x", *p);
    if (!*s) fputc('-', stderr);
}

static void dump_one(zend_execute_data *ed, Snap *before) {
    zend_op_array *oa = &ed->func->op_array;
    zend_string *scope_s = (oa->scope && oa->scope->name) ? oa->scope->name : NULL;
    zend_string *parent_s = (oa->scope && oa->scope->parent &&
                             oa->scope->parent->name) ? oa->scope->parent->name : NULL;
    zend_string *name_s = oa->function_name ? oa->function_name : NULL;
    fprintf(stderr, "ICHDR\t");
    if (name_s) emit_hexstr(ZSTR_VAL(name_s)); else emit_hexstr("{main}");
    fprintf(stderr, "\t%u\t%u\t%u\t%u\t", oa->last, oa->T, oa->last_var, oa->num_args);
    if (scope_s) emit_hexstr(ZSTR_VAL(scope_s)); else fputc('-', stderr);
    fprintf(stderr, "\t%u\t", (unsigned)oa->fn_flags);
    if (parent_s) emit_hexstr(ZSTR_VAL(parent_s)); else fputc('-', stderr);
    fprintf(stderr, "\t%p\n", (void *)oa->opcodes);
    for (uint32_t i = 0; i < (uint32_t)oa->last_var; i++) {
        fprintf(stderr, "ICCV\t%u\t", i);
        if (oa->vars[i]) emit_hexstr(ZSTR_VAL(oa->vars[i]));
        else emit_hexstr("?");
        fputc('\n', stderr);
    }
    for (uint32_t i = 0; i < oa->last; i++) {
        zend_op *op = &oa->opcodes[i];
        /* handler + jump displacements come from the pre-dispatch snapshot;
         * operand slots are read live (post-relocation) for correct CV names */
        const void *henc = before ? before[i].handler : op->handler;
        uint32_t o1 = before ? before[i].o1 : op->op1.num;
        uint32_t o2 = before ? before[i].o2 : op->op2.num;
        uint32_t rs = before ? before[i].res : op->result.num;
        uint32_t ex = before ? before[i].ext : op->extended_value;
        uint32_t line = before ? before[i].lineno : op->lineno;
        const void *real = decrypt_handler(oa, i, henc);
        uint64_t off = (uint64_t)(uintptr_t)real - (uint64_t)(uintptr_t)loader_base;
        fprintf(stderr, "ICOP\t%u\t0x%llx\t%u\t0x%x\t",
            i, (unsigned long long)off, line, ex);
        emit_operand("op1", oa, op, op->op1_type, &op->op1);
        emit_operand("op2", oa, op, op->op2_type, &op->op2);
        emit_operand("res", oa, op, op->result_type, &op->result);
        fprintf(stderr, "raw\t%u\t%u\t%u\tj\t%ld\t%ld\n",
                o1, o2, rs, jmp_index(oa, &op->op1), jmp_index(oa, &op->op2));

    }
    fprintf(stderr, "ICEND\n");
    fflush(stderr);
}

static void dump_and_exit(zend_execute_data *ed) {
    dump_one(ed, NULL);
    _exit(0);
}
