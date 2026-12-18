# Third-party notices

## ionCube unpacker

`payload/ic_patch.c` and the compiled `payload/ic_patch.so` are derived from
[portbuster/ioncube-unpacker](https://codeberg.org/portbuster/ioncube-unpacker).
The original project recovers PHP source from ionCube-encoded files by letting
the ionCube Loader decrypt bytecode and snapshotting the decoded op_arrays.
This package reuses its `LD_PRELOAD`/inline-hook and op_array-inspection
mechanisms, and adds a patch mode used to alter three EVE-NG functions in
memory.

The original project is distributed under the MIT License:

```text
MIT License

Copyright (c) 2026 ionCube unpacker contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

The hook is also based on the technique described by Julien Voisin in
[Unpacking ionCube](https://dustri.org/b/unpacking-ioncube.html)
("Layer 2: the easiest disassembler is the loader itself").

## EVE-NG and ionCube

EVE-NG is a product of EVE-NG Ltd. The ionCube Loader and ionCube Encoder are
products of ionCube Ltd. This repository is unofficial and does not redistribute
EVE-NG, the ionCube Loader, or any EVE-NG license file. It installs a small
runtime hook compiled for the PHP/Zend and ionCube ABI of the tested EVE-NG
release.

## PHP headers

The hook is compiled against the installed PHP 8.3 development headers. No PHP
source or headers are redistributed in this package; only the compiled hook and
its source are provided. PHP is distributed under the PHP License. Review the
relevant licenses before redistributing the compiled binary.
