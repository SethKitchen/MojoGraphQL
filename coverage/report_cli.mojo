# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Print the coverage report, and fail when something is not covered.

    report_cli <manifest.txt> <hits.bin>
"""

from std.sys import argv, exit

from coverage.report import Report


def main() raises:
    """Report the run that the command line names.

    Raises:
        Error: If a file cannot be read, or the manifest is not valid.
    """
    var arguments = argv()
    var manifest: String
    with open(String(arguments[1]), "r") as file:
        manifest = file.read()
    var records: List[UInt8]
    with open(String(arguments[2]), "r") as file:
        records = file.read_bytes()
    var report = Report(manifest, records)
    print(report.text, end="")
    if not report.total.is_complete():
        print("Coverage is not complete.")
        exit(1)
    print("Coverage is complete.")
