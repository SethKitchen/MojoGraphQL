# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Instrument the library modules in the build folder of `make coverage`.

    build_cli <folder> <module.mojo>... --tests <suite.mojo>...

The program writes the instrumented copy of each module, a call that opens
the record file in each suite, `manifest.txt`, and an empty `hits.bin`.
"""

from std.sys import argv

from coverage.instrument import Plan, instrument, open_records


def _read(path: String) raises -> String:
    """Return the text of a file."""
    with open(path, "r") as file:
        return file.read()


def _write(path: String, text: String) raises:
    """Write the text of a file."""
    with open(path, "w") as file:
        file.write(text)


def main() raises:
    """Instrument the modules that the command line names.

    Raises:
        Error: If a file cannot be read or written, or a module has a form
            that the tool cannot measure.
    """
    var arguments = argv()
    var folder = String(arguments[1]) + "/"
    var plan = Plan()
    var tests = False
    var modules = 0
    for index in range(2, len(arguments)):
        var path = String(arguments[index])
        if path == "--tests":
            tests = True
        elif tests:
            _write(folder + path, open_records(_read(folder + path)))
        else:
            var copy: String
            try:
                copy = instrument(path, _read(path), plan)
            except error:
                raise Error(path + ": " + String(error))
            _write(folder + path, copy)
            modules += 1
    _write(folder + "manifest.txt", plan.manifest)
    _write(folder + "hits.bin", String("\0") * plan.next_table)
    print("Instrumented", modules, "modules:", plan.next_outcome, "outcomes.")
