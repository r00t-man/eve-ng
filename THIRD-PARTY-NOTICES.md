# Сторонние компоненты

## Распаковщик ionCube

Файлы `payload/ic_patch.c` и скомпилированный `payload/ic_patch.so` созданы на основе
[portbuster/ioncube-unpacker](https://codeberg.org/portbuster/ioncube-unpacker).
Исходный проект восстанавливает исходный код PHP из файлов, закодированных ionCube:
загрузчик ionCube расшифровывает байт-код, а распаковщик снимает состояние массива
`op_array`. В этом пакете используются механизмы `LD_PRELOAD`, встроенных хуков и
инспекции `op_array`, а также добавлен режим патча для изменения трёх функций EVE-NG
в памяти.

Исходный проект распространяется по лицензии MIT. Ниже приведён оригинальный текст
лицензии на английском:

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

Хук также основан на методике, описанной Julien Voisin в статье
[Unpacking ionCube](https://dustri.org/b/unpacking-ioncube.html)
(«Layer 2: the easiest disassembler is the loader itself»).

## EVE-NG и ionCube

EVE-NG является продуктом EVE-NG Ltd. IonCube Loader и ionCube Encoder являются
продуктами ionCube Ltd. Этот репозиторий неофициальный и не распространяет EVE-NG,
ionCube Loader или какой-либо лицензионный файл EVE-NG. Он устанавливает небольшой
runtime-хук, собранный под ABI PHP/Zend и ionCube протестированного выпуска EVE-NG.

## Заголовки PHP

Хук собирается с использованием установленных заголовков разработки PHP 8.3.
Исходные коды и заголовки PHP в этот пакет не входят: предоставляются только
скомпилированный хук и его исходный код. PHP распространяется по лицензии PHP.
Перед распространением скомпилированного бинарного файла ознакомьтесь с
соответствующими лицензиями.
