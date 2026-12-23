# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests ported from graphql-go-tools v2
`v2/pkg/astnormalization/selection_merge_scans_test.go`.

Upstream also compares the pairs that `OnMergeFields` gets. This port has no
such hook, so the printed order shows the merges.
"""

from _norm import *
from std.testing import TestSuite

comptime MERGE_SCANS_DEFINITION = """
	type Query {
		hello: String
		child: Child
	}

	type Child {
		a: String
		b: String
		c: String
	}

	directive @tag(value: Int) on INLINE_FRAGMENT
"""


def test_leaves() raises:
    run(
        deduplicate_pass,
        MERGE_SCANS_DEFINITION,
        "{ a: hello b: hello c: hello a: hello a: hello b: hello c: hello }",
        "{ a: hello b: hello c: hello }",
    )


def test_parents() raises:
    run(
        merge_pass,
        MERGE_SCANS_DEFINITION,
        """
				{
					a: child { a }
					b: child { b }
					c: child { c }
					a: child { b }
					a: child { c }
					b: child { a }
					c: child { a }
				}""",
        """
				{
					a: child { a b c }
					b: child { b a }
					c: child { c a }
				}""",
    )


def test_inline_fragments() raises:
    run(
        merge_pass,
        MERGE_SCANS_DEFINITION,
        """
			{
				... on Query @tag(value: 1) { hello }
				... on Query @tag(value: 2) { hello }
				child { a }
				... on Query @tag(value: 1) { a: hello }
				... on Query @tag(value: 1) { b: hello }
				... on Query @tag(value: 2) { c: hello }
			}""",
        """
			{
				... on Query @tag(value: 1) { hello a: hello b: hello }
				... on Query @tag(value: 2) { hello c: hello }
				child { a }
			}""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
