# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Supergraphs of the random plan tests, made for this port.

A generator made them, and a script removed the parts that the plan does not
need. Upstream has no such fixtures.
"""


def schema_1() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
  D @join__graph(name: "d", url: "http://d")
}

type T0 implements I0 & I1
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: C, interface: "I0")
  @join__implements(graph: D, interface: "I0")
  @join__implements(graph: A, interface: "I1")
  @join__implements(graph: D, interface: "I1")
  @join__type(graph: A, key: "id")
  @join__type(graph: A, key: "s1")
  @join__type(graph: C, key: "id")
  @join__type(graph: C, key: "s1")
  @join__type(graph: D, key: "id")
  @join__type(graph: D, key: "s1") {
  id: ID!
  s0: String @join__field(graph: A) @join__field(graph: D)
  s1: String @join__field(graph: C)
  o1: I1 @join__field(graph: A, provides: "s1") @join__field(graph: D, provides: "s1")
}

type T1 implements I1
  @join__implements(graph: A, interface: "I1")
  @join__implements(graph: B, interface: "I1")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  s0: String @join__field(graph: A) @join__field(graph: B, external: true)
  s1: String @join__field(graph: C)
  o1: I1 @join__field(graph: B, type: "T1")
}

type T2 implements I0 & I1
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: C, interface: "I0")
  @join__implements(graph: D, interface: "I0")
  @join__implements(graph: A, interface: "I1")
  @join__implements(graph: B, interface: "I1")
  @join__implements(graph: D, interface: "I1")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id")
  @join__type(graph: D, key: "id") {
  id: ID!
  s0: String @join__field(graph: A) @join__field(graph: C) @join__field(graph: D)
  s1: String @join__field(graph: A) @join__field(graph: B) @join__field(graph: D)
  s2: String @join__field(graph: A)
  o0: T0 @join__field(graph: C)
  o1: I1 @join__field(graph: D, type: "T0")
  r1: String @join__field(graph: D, requires: "o0 { s1 }")
}

interface I1
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: D, key: "id") {
  id: ID!
  s0: String @join__field(graph: B)
  s1: String @join__field(graph: A) @join__field(graph: D)
  o1: I1 @join__field(graph: A, provides: "s0", type: "T1")
}

union U0
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__unionMember(graph: A, member: "T0")
  @join__unionMember(graph: A, member: "T2")
  @join__unionMember(graph: B, member: "T1")
  @join__unionMember(graph: C, member: "T0")
  @join__unionMember(graph: C, member: "T1")
  @join__unionMember(graph: C, member: "T2")
  @join__unionMember(graph: C, member: "T3")
 = T0 | T1 | T2 | T3

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  q2: [T2] @join__field(graph: A)
  q3: [String] @join__field(graph: A) @join__field(graph: B)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  m0: U0 @join__field(graph: A, provides: "... on T0 { s1 }") @join__field(graph: C)
}
"""


def schema_2() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
  D @join__graph(name: "d", url: "http://d")
}

type T0 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__implements(graph: C, interface: "I0")
  @join__type(graph: A, key: "id", resolvable: false)
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id")
  @join__type(graph: D, key: "id")
  @context(name: "a__c")
  @context(name: "b__c")
  @context(name: "c__c")
  @context(name: "d__c") {
  id: ID!
  s0: String @join__field(graph: B) @join__field(graph: D)
  o0: T1
}

type T1 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__implements(graph: C, interface: "I0")
  @join__type(graph: A, key: "id", resolvable: false)
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id")
  @join__type(graph: D, key: "id") {
  id: ID!
  s0: String @join__field(graph: B) @join__field(graph: D)
  s1: String @join__field(graph: A) @join__field(graph: D)
  o0: T1
  o1: [U0!]! @join__field(graph: A, provides: "... on T0 { s0 }") @join__field(graph: D, provides: "... on T1 { s1 }")
  r0: String @join__field(graph: B, requires: "o0 { id s0 } s1")
  c0: U0 @join__field(graph: D, contextArguments: [{context: "d__c", name: "v", type: "String", selection: " { id }"}])
}

interface I0
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  o0: T1 @join__field(graph: A) @join__field(graph: B, provides: "s0") @join__field(graph: C)
}

union U0
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: D)
  @join__unionMember(graph: A, member: "T0")
  @join__unionMember(graph: A, member: "T1")
  @join__unionMember(graph: B, member: "T0")
  @join__unionMember(graph: B, member: "T1")
  @join__unionMember(graph: D, member: "T0")
  @join__unionMember(graph: D, member: "T1")
 = T0 | T1

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  q2: [I0] @join__field(graph: B)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  m0: T0 @join__field(graph: A)
}
"""


def schema_3() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
  D @join__graph(name: "d", url: "http://d")
}

interface Node
  @join__type(graph: B) {
  id: ID!
}

union Mix
  @join__type(graph: D)
  @join__unionMember(graph: D, member: "T1")
  @join__unionMember(graph: D, member: "T3")
 = T1 | T3

type T1
  @join__type(graph: A)
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id")
  @join__type(graph: D, key: "id") {
  id: ID!
  s: String
  a: String @join__field(graph: B)
  b: String @join__field(graph: A) @join__field(graph: B) @join__field(graph: C)
  sib: [Node] @join__field(graph: A, type: "[T2]") @join__field(graph: B, type: "[T2]") @join__field(graph: D, type: "[T2]")
}

type T2 implements Node
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A)
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id")
  @join__type(graph: D, key: "id") {
  id: ID!
  s: String
  a: String @join__field(graph: B)
  b: String @join__field(graph: A) @join__field(graph: B) @join__field(graph: C)
  c: String @join__field(graph: C) @join__field(graph: D)
  sib: [Node] @join__field(graph: A, type: "[T2]") @join__field(graph: B, type: "[T2]") @join__field(graph: D, type: "[T2]")
}

type T3
  @join__type(graph: A)
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id")
  @join__type(graph: D, key: "id") {
  id: ID!
  s: String
  a: String @join__field(graph: B)
  b: String @join__field(graph: A) @join__field(graph: B) @join__field(graph: C)
  sib: [Node] @join__field(graph: A, type: "[T2]") @join__field(graph: B, type: "[T2]") @join__field(graph: D, type: "[T2]")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  q2: [Node] @join__field(graph: A, type: "[T2]") @join__field(graph: B, type: "[Node]") @join__field(graph: C, type: "[T2]")
}
"""


def schema_4() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
  mutation: Mutation
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T1 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__implements(graph: C, interface: "I0")
  @join__type(graph: A, key: "s0")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "s0") {
  id: ID!
  s0: String @join__field(graph: B)
  s1: String @join__field(graph: A, external: true) @join__field(graph: C)
  o0: [T1] @join__field(graph: C)
  r0: String @join__field(graph: A, requires: "o0 { s0 }")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q0: [I1] @join__field(graph: A)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m1: [T1] @join__field(graph: A) @join__field(graph: B)
  m2: [String] @join__field(graph: A) @join__field(graph: C)
}
"""


def schema_5() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

interface Node
  @join__type(graph: B)
  @join__type(graph: C) {
  id: ID!
  s: String
}

union Mix
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__unionMember(graph: A, member: "T1")
  @join__unionMember(graph: A, member: "T2")
  @join__unionMember(graph: A, member: "T3")
  @join__unionMember(graph: A, member: "T4")
  @join__unionMember(graph: B, member: "T2")
  @join__unionMember(graph: B, member: "T3")
  @join__unionMember(graph: B, member: "T4")
  @join__unionMember(graph: C, member: "T2")
  @join__unionMember(graph: C, member: "T3")
  @join__unionMember(graph: C, member: "T4")
 = T1 | T2 | T3 | T4

type T1 implements Node
  @join__implements(graph: B, interface: "Node")
  @join__implements(graph: C, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B)
  @join__type(graph: C, key: "id") {
  id: ID!
  s: String
  a: String @join__field(graph: C)
  b: String @join__field(graph: A)
  c: String @join__field(graph: B) @join__field(graph: C)
  sib: [Node] @join__field(graph: B)
  r: String @join__field(graph: A, requires: "a")
}

type T2 implements Node
  @join__implements(graph: B, interface: "Node")
  @join__implements(graph: C, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B)
  @join__type(graph: C, key: "id") {
  id: ID!
  s: String
  a: String @join__field(graph: C)
  b: String @join__field(graph: A)
  c: String @join__field(graph: B) @join__field(graph: C)
  sib: [Node] @join__field(graph: B)
  r: String @join__field(graph: A, requires: "a")
}

type T3 implements Node
  @join__implements(graph: B, interface: "Node")
  @join__implements(graph: C, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B)
  @join__type(graph: C, key: "id") {
  id: ID!
  s: String
  a: String @join__field(graph: C)
  b: String @join__field(graph: A)
  c: String @join__field(graph: B) @join__field(graph: C)
  sib: [Node] @join__field(graph: B)
  r: String @join__field(graph: A, requires: "a")
}

type T4
  @join__type(graph: A, key: "id")
  @join__type(graph: B)
  @join__type(graph: C, key: "id") {
  id: ID!
  s: String
  a: String @join__field(graph: C)
  b: String @join__field(graph: A)
  c: String @join__field(graph: B) @join__field(graph: C)
  sib: [Node] @join__field(graph: B)
  r: String @join__field(graph: A, requires: "a")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q0: [Node] @join__field(graph: B, type: "[Node]")
  q1: [Mix] @join__field(graph: A) @join__field(graph: B, type: "[T1]") @join__field(graph: C)
  q2: [Node] @join__field(graph: A, type: "[T2]") @join__field(graph: B)
  q3: [Mix] @join__field(graph: A, type: "[T4]") @join__field(graph: B, type: "[T4]") @join__field(graph: C)
}
"""


def schema_6() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

type T0 implements I0
  @join__implements(graph: B, interface: "I0")
  @join__type(graph: B, key: "s0")
  @context(name: "b__c") {
  s0: String @join__field(graph: B)
  s1: String
  o0: [I0]
  o1: [I0]
}

type T1 implements I0
  @join__implements(graph: B, interface: "I0")
  @join__type(graph: B) {
  id: ID!
  s0: String
  o0: [I0]
  c1: String @join__field(graph: B, contextArguments: [{context: "b__c", name: "v", type: "String", selection: " { o0 { id } }"}])
}

interface I0
  @join__type(graph: A, key: "id", isInterfaceObject: true)
  @join__type(graph: B, key: "id s1") {
  id: ID!
  s1: String @join__field(graph: B)
  o0: [I0] @join__field(graph: B)
}

type Query
  @join__type(graph: A)
  @join__type(graph: B) {
  q2: [T0] @join__field(graph: B, provides: "s1")
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B) {
  m0: T1 @join__field(graph: B, provides: "id s0")
}
"""


def schema_7() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
  mutation: Mutation
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

type P
  @join__type(graph: A)
  @join__type(graph: B) {
  a: String @join__field(graph: A)
  b: String @join__field(graph: B)
}

type Query
  @join__type(graph: A)
  @join__type(graph: B) {
  p: P
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B) {
  m1: P
}
"""


def schema_8() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

interface Node
  @join__type(graph: A)
  @join__type(graph: B) {
  id: ID!
}

union Mix
  @join__type(graph: A)
  @join__type(graph: C)
  @join__unionMember(graph: A, member: "T1")
  @join__unionMember(graph: A, member: "T2")
  @join__unionMember(graph: C, member: "T1")
  @join__unionMember(graph: C, member: "T2")
 = T1 | T2

type T1 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  c: String @join__field(graph: C)
  r: String @join__field(graph: A, requires: "c")
}

type T2 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  c: String @join__field(graph: C)
  r: String @join__field(graph: A, requires: "c")
}

type T3 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  n4: [Node] @join__field(graph: C, type: "[Mix]") @join__field(graph: B)
}
"""


def schema_9() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T0 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__implements(graph: C, interface: "I0")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  s0: String @join__field(graph: A) @join__field(graph: C)
  s1: String @join__field(graph: A) @join__field(graph: B, override: "c") @join__field(graph: C, external: true)
  o0: U0 @join__field(graph: B, provides: "... on T0 { s0 }") @join__field(graph: C, provides: "... on T0 { s0 }")
  r0: String @join__field(graph: B, requires: "s1 s0")
  r1: String @join__field(graph: B, requires: "r0")
}

type T1 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__implements(graph: C, interface: "I0")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  s1: String @join__field(graph: A) @join__field(graph: B, override: "c") @join__field(graph: C, external: true)
}

interface I0
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  id: ID!
}

union U0
  @join__type(graph: B)
  @join__type(graph: C)
  @join__unionMember(graph: B, member: "T0")
  @join__unionMember(graph: B, member: "T1")
  @join__unionMember(graph: C, member: "T0")
  @join__unionMember(graph: C, member: "T1")
 = T0 | T1

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q2: U0 @join__field(graph: C)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: [T1] @join__field(graph: A) @join__field(graph: C)
}
"""


def schema_10() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
  D @join__graph(name: "d", url: "http://d")
}

type T0 implements I0
  @join__implements(graph: B, interface: "I0")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  s0: String
  o0: T2 @join__field(graph: B, provides: "s0")
}

type T1 implements I0
  @join__type(graph: D, key: "id") {
  id: ID!
  s0: String @join__field(graph: D)
  s1: String
  o0: T2 @join__field(graph: D)
  o1: T1
}

type T2
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: D, key: "id") {
  id: ID!
  s0: String @join__field(graph: B)
  s1: String @join__field(graph: B)
  s2(p: Int): String @join__field(graph: B, override: "c") @join__field(graph: D)
  o0: T2 @join__field(graph: B)
  o1: T1 @join__field(graph: D)
  r1: String @join__field(graph: D, requires: "o1 { id } s1") @join__field(graph: B)
  q: Query @join__field(graph: D)
}

interface I0
  @join__type(graph: A, key: "s0", isInterfaceObject: true)
  @join__type(graph: B, key: "id") {
  id: ID!
  s0: String
  o0: T2 @join__field(graph: B)
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  q0: [String] @join__field(graph: B)
  q1: I0 @join__field(graph: A, provides: "s0") @join__field(graph: B, type: "T0")
  q2: String @join__field(graph: B)
  q3: T1 @join__field(graph: D)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  m0: T0 @join__field(graph: C)
}
"""


def schema_11() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

type T0 implements I0
  @join__implements(graph: B, interface: "I0")
  @join__type(graph: B, key: "s0") {
  s0: String @join__field(graph: B)
  o0: [I0!]! @join__field(graph: B)
  o1: T2 @join__field(graph: B)
}

type T1 implements I0
  @join__implements(graph: B, interface: "I0")
  @join__type(graph: B, key: "s0")
  @context(name: "b__c") {
  id: ID!
  s0: String
  s1: String
  s2(p: Int): String @join__field(graph: B)
  o1: T2
}

type T2
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id") {
  id: ID!
  s0: String @join__field(graph: A) @join__field(graph: B, external: true)
  s1: String @join__field(graph: A)
  s2(p: Int): String @join__field(graph: B)
  o0: [I0!]! @join__field(graph: B)
  o1: T2 @join__field(graph: B, provides: "s1")
  r0: String @join__field(graph: B, requires: "s2(p: 1) s1")
  c0: String @join__field(graph: A, contextArguments: [{context: "a__c", name: "v", type: "String!", selection: " { ... on T0 { s0 } ... on T1 { s1 } }"}, {context: "a__c", name: "w", type: "String!", selection: " { x: s0 }"}], requires: "s0")
}

interface I0
  @join__type(graph: A, key: "id", isInterfaceObject: true)
  @join__type(graph: B, key: "id") {
  id: ID!
  s0: String @join__field(graph: A)
  s1: String
  o1: T2
}

union U0
  @join__type(graph: A)
  @join__unionMember(graph: A, member: "T0")
  @join__unionMember(graph: A, member: "T1")
 = T0 | T1

type Query
  @join__type(graph: A)
  @join__type(graph: B) {
  q0: T2 @join__field(graph: A)
  q2: String @join__field(graph: A)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B) {
  m0: I0 @join__field(graph: A, type: "I0")
}
"""


def schema_12() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(
  graph: join__Graph
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(
  graph: join__Graph!
) repeatable on UNION

directive @link(
  url: String
) repeatable on SCHEMA

scalar join__FieldSet

enum join__Graph {
  LIBRARY @join__graph(name: "library", url: "http://library/graphql")
  RECOMMENDER
    @join__graph(name: "recommender", url: "http://recommender/graphql")
}

scalar link__Import

enum link__Purpose {
  EXECUTION
}

type Query @join__type(graph: RECOMMENDER) {
  books: [BookListing!]! @join__field(graph: LIBRARY)
}

type BookListing
  @join__type(graph: LIBRARY, key: "edition { isbn }")
  @join__type(graph: RECOMMENDER, key: "edition { isbn }") {
  edition: BookEdition!
  isRecommended: Boolean
    @join__field(graph: RECOMMENDER, requires: "edition { book { catalogId } }")
}

type BookEdition @join__type(graph: LIBRARY) @join__type(graph: RECOMMENDER) {
  isbn: ID!
  book: Book!
    @join__field(graph: LIBRARY)
    @join__field(graph: RECOMMENDER, external: true)
}

type Book @join__type(graph: LIBRARY) @join__type(graph: RECOMMENDER) {
  catalogId: ID!
    @join__field(graph: LIBRARY)
    @join__field(graph: RECOMMENDER, external: true)
}
"""


def schema_13() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
  D @join__graph(name: "d", url: "http://d")
}

type T0 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: D, interface: "I0")
  @join__type(graph: A, key: "id")
  @join__type(graph: D, key: "s0") {
  id: ID!
  s0: String @join__field(graph: A) @join__field(graph: D)
}

type T1 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: C, interface: "I0")
  @join__implements(graph: D, interface: "I0")
  @join__type(graph: A)
  @join__type(graph: C)
  @join__type(graph: C, key: "s1")
  @join__type(graph: D) {
  id: ID!
  s1: String @join__field(graph: A) @join__field(graph: C) @join__field(graph: D)
}

interface I0
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "s0", isInterfaceObject: true)
  @join__type(graph: C, key: "id")
  @join__type(graph: D, key: "id", resolvable: false) {
  id: ID!
  s0: String
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  q1: [I0] @join__field(graph: B)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  m0: [String] @join__field(graph: A)
}
"""


def schema_14() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean, overrideLabel: String, contextArguments: [join__ContextArgument!]) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

input join__ContextArgument {
  name: String!
}

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

scalar join__FieldSet

scalar join__FieldValue

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY
  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

enum join__Graph {
  SOCIAL @join__graph(name: "social", url: "http://0.0.0.0:4200/social")
  USERS @join__graph(name: "users", url: "http://0.0.0.0:4200/users")
}

type Query @join__type(graph: SOCIAL) @join__type(graph: USERS) {
  me: Account @join__field(graph: SOCIAL)
}

type User implements Account @join__implements(graph: USERS, interface: "Account") {
  id: ID!
  name: String!
  friends: [Account!]! @join__field
}

interface Account @join__type(graph: SOCIAL, key: "id", isInterfaceObject: true) @join__type(graph: USERS, key: "id") {
  id: ID!
  friends: [Account!]! @join__field(graph: SOCIAL)
}
"""


def schema_15() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

interface Node
  @join__type(graph: A)
  @join__type(graph: B) {
  id: ID!
}

type T1 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
}

type T2 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  nodes: [Node] @join__field(graph: A) @join__field(graph: B)
}
"""


def schema_16() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) @link(url: "https://specs.apollo.dev/inaccessible/v0.2", for: SECURITY) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__field(
  graph: join__Graph
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

input join__ContextArgument {
  name: String!
}

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

scalar join__FieldSet

scalar join__FieldValue

directive @context(name: String!) repeatable on OBJECT | INTERFACE | UNION

directive @context__fromContext(field: context__ContextFieldValue) on ARGUMENT_DEFINITION

scalar context__ContextFieldValue

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY
  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

directive @inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ENUM | ENUM_VALUE | SCALAR | INPUT_OBJECT | INPUT_FIELD_DEFINITION | ARGUMENT_DEFINITION

enum join__Graph {
  A @join__graph(name: "a", url: "")
  B @join__graph(name: "b", url: "")
}

type Query @join__type(graph: A) @join__type(graph: B) {
  account: Account @join__field(graph: A)
}

type Mutation @join__type(graph: A) {
  updateUser(id: ID!): User
}

type User implements Account @join__type(graph: A, key: "id") @join__implements(graph: A, interface: "Account") @context(name: "a__user") {
  id: ID!
  currency: String
  child: User
  txs: [Transaction]
}

type Other implements Account @join__type(graph: A) @join__implements(graph: A, interface: "Account") @context(name: "a__user") {
  currency: String
  txs: [Transaction]
}

type Transaction @join__type(graph: A, key: "id") @join__type(graph: B, key: "id") {
  id: ID!
  base: Int @join__field(graph: A, external: true) @join__field(graph: B)
  amount(multiplier: Int): Int @join__field(
    graph: A
    contextArguments: [{context: "a__user", name: "code", type: "String", selection: " { currency }"}]
  )
  required(multiplier: Int): Int @join__field(
    graph: A
    requires: "base"
    contextArguments: [{context: "a__user", name: "code", type: "String", selection: " { currency }"}]
  )
  fromInterface: Int @join__field(
    graph: A
    contextArguments: [{context: "a__account", name: "code", type: "String", selection: " { currency }"}]
  )
  fromUnion: Int @join__field(
    graph: A
    contextArguments: [{context: "a__viewer", name: "code", type: "String", selection: " ... on User { currency } ... on Other { currency }"}]
  )
}

interface Account @join__type(graph: A) @context(name: "a__account") {
  currency: String
  txs: [Transaction]
}

union Viewer @join__type(graph: A) @join__unionMember(graph: A, member: "User") @join__unionMember(graph: A, member: "Other") @context(name: "a__viewer") = User | Other
"""


def schema_17() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T1 implements I0 & I1
  @join__implements(graph: C, interface: "I0")
  @join__implements(graph: C, interface: "I1")
  @join__type(graph: C, key: "id", resolvable: false) {
  s1: String @join__field(graph: C)
}

interface I1
  @join__type(graph: B)
  @join__type(graph: C) {
  s0: String
  s1: String @join__field(graph: B)
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q1: I1 @join__field(graph: B, type: "T2") @join__field(graph: C, provides: "s1")
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: U0 @join__field(graph: A)
}
"""


def schema_18() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @context(name: "a__root") {
  locale: String @join__field(graph: A)
  user: User @join__field(graph: A)
}

type User
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @context(name: "a__user") {
  id: ID!
  greeting: String @join__field(graph: A, contextArguments: [{context: "a__root", name: "locale", type: "String", selection: "{ locale }"}])
  card: Card @join__field(graph: A)
}

type Card
  @join__type(graph: A, key: "id") {
  id: ID!
  label: String @join__field(graph: A, contextArguments: [{context: "a__user", name: "text", type: "String", selection: "{ greeting }"}])
  deep: String @join__field(graph: A, contextArguments: [{context: "a__root", name: "d", type: "String", selection: "{ user { card { label } } }"}])
}
"""


def schema_19() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

type T0 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id") {
  id: ID!
  s0: String @join__field(graph: B)
  s1: String @join__field(graph: A)
  o0: [T0!]! @join__field(graph: A, provides: "s0")
  o1: I0 @join__field(graph: A, provides: "s0")
}

type T1 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id") {
  id: ID!
  s0: String @join__field(graph: B)
  o0: [T0!]! @join__field(graph: A, provides: "s0")
  o1: I0 @join__field(graph: A, provides: "s0")
}

type T2 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id") {
  id: ID!
  s0: String @join__field(graph: B)
  o0: [T0!]! @join__field(graph: A, provides: "s0")
  o1: I0 @join__field(graph: A, provides: "s0")
}

interface I0
  @join__type(graph: A)
  @join__type(graph: B) {
  id: ID!
  s0: String @join__field(graph: A)
  o0: [T0!]! @join__field(graph: B)
  o1: I0 @join__field(graph: A, type: "T0")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B) {
  q0: I0
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B) {
  m0: I0 @join__field(graph: B)
}
"""


def schema_20() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

interface Node
  @join__type(graph: A)
  @join__type(graph: B) {
  s: String
}

union Mix
  @join__type(graph: A)
  @join__type(graph: C)
  @join__unionMember(graph: A, member: "T1")
  @join__unionMember(graph: A, member: "T2")
  @join__unionMember(graph: C, member: "T1")
  @join__unionMember(graph: C, member: "T2")
 = T1 | T2

type T1 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  s: String
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  n5: [Node] @join__field(graph: C, type: "[Mix]") @join__field(graph: A, type: "[T1]")
}
"""


def schema_21() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

union Mix
  @join__type(graph: A)
  @join__type(graph: B)
  @join__unionMember(graph: A, member: "T2")
  @join__unionMember(graph: A, member: "T3")
  @join__unionMember(graph: A, member: "T4")
  @join__unionMember(graph: B, member: "T1")
  @join__unionMember(graph: B, member: "T2")
  @join__unionMember(graph: B, member: "T3")
  @join__unionMember(graph: B, member: "T4")
 = T1 | T2 | T3 | T4

type T2 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id") {
  id: ID!
}

type T3 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id") {
  id: ID!
  b: String @join__field(graph: B)
}

type T4 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id") {
  id: ID!
  b: String @join__field(graph: B)
}

type Query
  @join__type(graph: A)
  @join__type(graph: B) {
  q1: [Mix] @join__field(graph: A, type: "[Mix]")
}
"""


def schema_22() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T0
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id")
  @context(name: "b__c")
  @context(name: "c__c") {
  id: ID!
  s0: String @join__field(graph: C, override: "a")
  o0: T3 @join__field(graph: C)
  o1: T0 @join__field(graph: B)
  r0: String @join__field(graph: C, requires: "o1 { ... on T0 { s0 } }")
}

type T1
  @join__type(graph: C)
  @context(name: "c__c") {
  s0: String
  o0: T3
  o1: T0
}

type T3
  @join__type(graph: C, key: "id") {
  id: ID!
  c1(p: Int): String @join__field(graph: C, contextArguments: [{context: "c__c", name: "v", type: "String", selection: " { s0 }"}, {context: "c__c", name: "w", type: "String!", selection: " { o0 { id } }"}])
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q0: T1 @join__field(graph: C)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: [T3] @join__field(graph: C)
}
"""


def schema_23() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T1
  @join__type(graph: A)
  @context(name: "a__c") {
  q: Query @join__field(graph: A)
}

type T2
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: B, key: "s1")
  @join__type(graph: C, key: "id")
  @join__type(graph: C, key: "s1") {
  id: ID!
  s1: Int @join__field(graph: A) @join__field(graph: C, external: true)
  o0: T1 @join__field(graph: A)
  c1: String @join__field(graph: B, contextArguments: [{context: "b__c", name: "v", type: "String", selection: " { s0 }"}])
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q0: T2 @join__field(graph: C)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: [T1] @join__field(graph: A)
}
"""


def schema_24() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/join/v0.3", for: EXECUTION)
{
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

type Book implements Media
  @join__implements(graph: A, interface: "Media")
  @join__implements(graph: B, interface: "Media")
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
  isbn: String @join__field(graph: B)
}

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY

  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

interface Media
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
}

type Movie implements Media
  @join__implements(graph: A, interface: "Media")
 
{
  id: ID!
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  media: [Media] @join__field(graph: A, type: "[Media]") @join__field(graph: B)
}
"""


def schema_25() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/join/v0.3", for: EXECUTION)
  @link(url: "https://specs.apollo.dev/inaccessible/v0.2", for: SECURITY) {
  query: Query
}

directive @inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(
  graph: join__Graph
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(
  graph: join__Graph!
) repeatable on UNION

directive @link(
  url: String
) repeatable on SCHEMA

scalar join__FieldSet

scalar link__Import

enum link__Purpose {
  SECURITY
  EXECUTION
}

enum join__Graph {
  S0 @join__graph(name: "s0", url: "http://localhost:4001/s0")
  S1 @join__graph(name: "s1", url: "http://localhost:4001/s1")
  S2 @join__graph(name: "s2", url: "http://localhost:4001/s2")
  S3 @join__graph(name: "s3", url: "http://localhost:4001/s3")
}

type Query
  @join__type(graph: S0)
  @join__type(graph: S1)
  @join__type(graph: S2)
  @join__type(graph: S3) {
  me: Account @join__field(graph: S3)
}

type AccountA implements Account
  @join__type(graph: S2, key: "notUsed")
  @join__type(graph: S3, key: "notUsed")
  @join__implements(graph: S3, interface: "Account") {
  notUsed: Boolean!
    @join__field(graph: S2, external: true)
    @join__field(graph: S3)
}

type AccountB implements Account
  @join__type(graph: S3, key: "notUsed")
  @join__implements(graph: S3, interface: "Account") {
  notUsed: Boolean! @join__field(graph: S3)
}

interface Account
  @join__type(graph: S0, key: "notUsed", isInterfaceObject: true)
  @join__type(graph: S1, key: "notUsed", isInterfaceObject: true)
  @join__type(graph: S3) {
  notUsed: Boolean!
}
"""


def schema_26() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

interface Node
  @join__type(graph: A)
  @join__type(graph: B) {
  s: String
}

union Mix
  @join__type(graph: A)
  @join__type(graph: C)
  @join__unionMember(graph: A, member: "T1")
  @join__unionMember(graph: A, member: "T2")
  @join__unionMember(graph: C, member: "T1")
  @join__unionMember(graph: C, member: "T2")
 = T1 | T2

type T1 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  s: String
  sib: [Node] @join__field(graph: A) @join__field(graph: C, type: "[Mix]")
}

type T2 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  s: String
  sib: [Node] @join__field(graph: A) @join__field(graph: C, type: "[Mix]")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  nodes: [Node] @join__field(graph: A) @join__field(graph: B)
}
"""


def schema_27() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

interface Node
  @join__type(graph: B) {
  id: ID!
}

type T1 implements Node
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B) {
  id: ID!
  s: String
  a: String @join__field(graph: B)
  b: String @join__field(graph: A)
  c: String
}

type T2 implements Node
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B) {
  id: ID!
  s: String
  a: String @join__field(graph: B)
  b: String @join__field(graph: A)
  c: String
}

type Query
  @join__type(graph: A)
  @join__type(graph: B) {
  q1: [Node] @join__field(graph: A, type: "[T1]")
}
"""


def schema_28() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION)
  @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__field(
  graph: join__Graph
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

input join__ContextArgument {
  name: String!
}

directive @join__implements(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(
  graph: join__Graph!
) repeatable on UNION

scalar join__FieldSet

scalar join__FieldValue

directive @context(name: String!) repeatable on OBJECT | INTERFACE | UNION

directive @context__fromContext(
  field: context__ContextFieldValue
) on ARGUMENT_DEFINITION

scalar context__ContextFieldValue

directive @link(
  url: String
) repeatable on SCHEMA

scalar link__Import

enum link__Purpose {
  SECURITY
  EXECUTION
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
}

type Member implements Account
  @join__type(graph: A, key: "id")
  @join__implements(graph: A, interface: "Account")
  @context(name: "a__memberCtx") {
  id: ID!
  wallet: Wallet
}

type Guest implements Account
  @join__type(graph: A, key: "id")
  @join__implements(graph: A, interface: "Account")
  @context(name: "a__memberCtx") {
  id: ID!
  wallet: Wallet
}

type Wallet @join__type(graph: A, key: "id") {
  id: ID!
  discount: Int
    @join__field(
      graph: A
      
    )
}

type Query @join__type(graph: A) {
  accounts: [Account]
}

interface Account {
  wallet: Wallet
}
"""


def schema_29() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

union Mix
  @join__type(graph: A)
  @join__type(graph: C)
  @join__unionMember(graph: A, member: "T1")
  @join__unionMember(graph: A, member: "T2")
  @join__unionMember(graph: C, member: "T1")
  @join__unionMember(graph: C, member: "T2")
 = T1 | T2

type T1 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  c: String @join__field(graph: C)
  r: String @join__field(graph: A, requires: "c")
}

type T2 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__implements(graph: B, interface: "Node")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  c: String @join__field(graph: C)
  r: String @join__field(graph: A, requires: "c")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  mix: [Mix] @join__field(graph: A) @join__field(graph: C)
}
"""


def schema_30() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.3", for: EXECUTION) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__field(
  graph: join__Graph
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

scalar join__FieldSet

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY
  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

enum join__Graph {
  CATALOG @join__graph(name: "catalog", url: "")
  INVENTORY @join__graph(name: "inventory", url: "")
  PRODUCTS @join__graph(name: "products", url: "")
  SHIPPING @join__graph(name: "shipping", url: "")
}

type Product @join__type(graph: CATALOG, key: "id") @join__type(graph: INVENTORY, key: "upc") @join__type(graph: PRODUCTS, key: "id") @join__type(graph: SHIPPING, key: "id sku") @join__type(graph: SHIPPING, key: "upc") {
  id: ID! @join__field(graph: CATALOG) @join__field(graph: PRODUCTS) @join__field(graph: SHIPPING)
  sku: String! @join__field(graph: CATALOG) @join__field(graph: SHIPPING)
  upc: String! @join__field(graph: INVENTORY)  @join__field(graph: SHIPPING)
  weight: Int @join__field(graph: INVENTORY) @join__field(graph: SHIPPING, external: true)
  shippingEstimate: Int @join__field(graph: SHIPPING, requires: "weight")
}

type Query @join__type(graph: CATALOG) @join__type(graph: INVENTORY) @join__type(graph: PRODUCTS) @join__type(graph: SHIPPING) {
  product: Product @join__field(graph: PRODUCTS)
}
"""


def schema_31() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T0 implements I0
  @join__implements(graph: B, interface: "I0")
  @join__type(graph: B, key: "id") {
  id: ID!
}

type T2
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id") {
  id: ID!
  s0: String @join__field(graph: B)
  c0(p: Int): String @join__field(graph: A, contextArguments: [{context: "a__c", name: "v", type: "String", selection: "{ ... on Query { q0 { id } } ... on T0 { id } }"}])
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @context(name: "a__c")
  @context(name: "b__c")
  @context(name: "c__c") {
  q0: [T0] @join__field(graph: B)
  q1: [T2] @join__field(graph: A, provides: "id s0") @join__field(graph: B)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: [T3]
}
"""


def schema_32() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """enum join__Graph {
    A @join__graph(name: "a", url: "http://a")
    B @join__graph(name: "b", url: "http://b")
}
type Query @join__type(graph: A) {
    users: [User]
    transaction: Transaction
    account: Account
    viewer: Viewer
    outer: Outer
    broken: Broken
}
interface Account @join__type(graph: A) @context(name: "a__account") {
    currency: String
    txs: [Transaction]
}
union Viewer @join__type(graph: A)
    @join__unionMember(graph: A, member: "User")
    @join__unionMember(graph: A, member: "Other")
    @context(name: "a__viewer") = User | Other
type User implements Account
    @join__type(graph: A, key: "id")
    @join__implements(graph: A, interface: "Account")
    @context(name: "a__user") {
    id: ID!
    currency: String
    child: User
    wrapper: Wrapper
    broken: Broken
    txs: [Transaction]
}
type Other @join__type(graph: A) {
    currency: String
    txs: [Transaction]
}
type Broken @join__type(graph: A) @context(name: "a__user") {
    currency: String @join__field(graph: A, external: true)
    txs: [Transaction]
}
type Transaction @join__type(graph: A, key: "id") @join__type(graph: B, key: "id") {
    id: ID!
    base: Int @join__field(graph: A)
    amount: Int @join__field(graph: A, contextArguments: [
        {name: "code", type: "String", context: "a__user", selection: "... on Other { currency }"}
    ])
    detail: User @join__field(graph: A, contextArguments: [
        {name: "code", type: "String", context: "a__user", selection: "... on Other { currency }"}
    ])
    remote: Int @join__field(graph: B, contextArguments: [
        {name: "code", type: "String", context: "a__user", selection: "... on Other { currency }"}
    ])
    fromInterface: Int @join__field(graph: A, contextArguments: [
        {name: "code", type: "String", context: "a__account", selection: "... on Other { currency }"}
    ])
    fromUnion: Int @join__field(graph: A, contextArguments: [
        {name: "code", type: "String", context: "a__viewer", selection: "... on User { currency } ... on Other { currency }"}
    ])
    required: Int @join__field(graph: A, requires: "base", contextArguments: [
        {name: "code", type: "String", context: "a__user", selection: "... on Other { currency }"}
    ])
    multiple: Int @join__field(graph: A, contextArguments: [
        {name: "code", type: "String", context: "a__user", selection: "... on Other { currency }"},
        {name: "outer", type: "String!", context: "a__outer", selection: "{ code }"}
    ])
}
"""


def schema_33() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/join/v0.3", for: EXECUTION)
  @link(url: "https://specs.apollo.dev/inaccessible/v0.2", for: SECURITY) {
  query: Query
}

directive @inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(
  graph: join__Graph
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(
  graph: join__Graph!
) repeatable on UNION

directive @link(
  url: String
) repeatable on SCHEMA

scalar join__FieldSet

enum join__Graph {
  AGENCY
    @join__graph(
      name: "agency"
      url: "http://localhost:4200/abstract-types/agency"
    )
  BOOKS
    @join__graph(
      name: "books"
      url: "http://localhost:4200/abstract-types/books"
    )
  INVENTORY
    @join__graph(
      name: "inventory"
      url: "http://localhost:4200/abstract-types/inventory"
    )
  MAGAZINES
    @join__graph(
      name: "magazines"
      url: "http://localhost:4200/abstract-types/magazines"
    )
  PRODUCTS
    @join__graph(
      name: "products"
      url: "http://localhost:4200/abstract-types/products"
    )
  REVIEWS
    @join__graph(
      name: "reviews"
      url: "http://localhost:4200/abstract-types/reviews"
    )
  USERS
    @join__graph(
      name: "users"
      url: "http://localhost:4200/abstract-types/users"
    )
}

scalar link__Import

enum link__Purpose {
  SECURITY
  EXECUTION
}

type Book implements Product & Similar
  @join__implements(graph: INVENTORY, interface: "Product")
  @join__implements(graph: PRODUCTS, interface: "Product")
  @join__implements(graph: PRODUCTS, interface: "Similar")
  @join__implements(graph: REVIEWS, interface: "Product")
  @join__implements(graph: REVIEWS, interface: "Similar")
  @join__type(graph: BOOKS, key: "id")
  @join__type(graph: INVENTORY, key: "id")
  @join__type(graph: PRODUCTS, key: "id")
  @join__type(graph: REVIEWS, key: "id") {
  id: ID!
  dimensions: ProductDimension
    @join__field(graph: INVENTORY, external: true)
    @join__field(graph: PRODUCTS)
    @join__field(graph: INVENTORY, requires: "dimensions { size weight }")
  similar: [Book]
    @join__field(graph: PRODUCTS)
    @join__field(graph: REVIEWS, external: true)
  reviews: [Review!]! @join__field(graph: REVIEWS)
  reviewsOfSimilar: [Review!]!
    @join__field(graph: REVIEWS, requires: "similar { id }")
}

type Magazine implements Product & Similar
  @join__implements(graph: INVENTORY, interface: "Product")
  @join__implements(graph: PRODUCTS, interface: "Product")
  @join__implements(graph: PRODUCTS, interface: "Similar")
  @join__implements(graph: REVIEWS, interface: "Product")
  @join__implements(graph: REVIEWS, interface: "Similar")
  @join__type(graph: INVENTORY, key: "id")
  @join__type(graph: MAGAZINES, key: "id")
  @join__type(graph: PRODUCTS, key: "id")
  @join__type(graph: REVIEWS, key: "id") {
  id: ID!
  dimensions: ProductDimension
    @join__field(graph: INVENTORY, external: true)
    @join__field(graph: PRODUCTS)
    @join__field(graph: INVENTORY, requires: "dimensions { size weight }")
  similar: [Magazine]
    @join__field(graph: PRODUCTS)
    @join__field(graph: REVIEWS, external: true)
  reviews: [Review!]! @join__field(graph: REVIEWS)
  reviewsOfSimilar: [Review!]!
    @join__field(graph: REVIEWS, requires: "similar { id }")
}

interface Product
  @join__type(graph: INVENTORY)
  @join__type(graph: PRODUCTS)
  @join__type(graph: REVIEWS) {
  id: ID!
  dimensions: ProductDimension
    @join__field(graph: INVENTORY)
    @join__field(graph: PRODUCTS)
  reviews: [Review!]! @join__field(graph: REVIEWS)
}

type ProductDimension
  @join__type(graph: INVENTORY)
  @join__type(graph: PRODUCTS) {
  size: String
}

type Query
  @join__type(graph: AGENCY)
  @join__type(graph: BOOKS)
  @join__type(graph: INVENTORY)
  @join__type(graph: MAGAZINES)
  @join__type(graph: PRODUCTS)
  @join__type(graph: REVIEWS)
  @join__type(graph: USERS) {
  products: [Product] @join__field(graph: PRODUCTS)
}

type Review @join__type(graph: REVIEWS) {
  product: Product
}
"""


def schema_34() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

type T0
  @join__type(graph: A, key: "id s1")
  @join__type(graph: B, key: "id") {
  id: ID!
  s1: Int @join__field(graph: A)
  s2: String @join__field(graph: B)
  o0: U0 @join__field(graph: B)
  o1: U0
  r0: String @join__field(graph: A, requires: "s2 o1 { ... on T0 { id } }")
}

type T1
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: B, key: "s1") {
  id: ID!
  s0: String @join__field(graph: A) @join__field(graph: B, external: true)
  s1: String @join__field(graph: A) @join__field(graph: B)
  o1: U0 @join__field(graph: B)
  r1: String @join__field(graph: A, requires: "s1")
}

union U0
  @join__type(graph: A)
  @join__type(graph: B)
  @join__unionMember(graph: A, member: "T0")
  @join__unionMember(graph: B, member: "T0")
  @join__unionMember(graph: B, member: "T1")
 = T0 | T1

type Query
  @join__type(graph: A)
  @join__type(graph: B) {
  q1: T0 @join__field(graph: A)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B) {
  m0: String
}
"""


def schema_35() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
  mutation: Mutation
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q0: I0 @join__field(graph: A)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: [U0] @join__field(graph: A)
}
"""


def schema_36() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T0 implements I1
  @join__implements(graph: A, interface: "I1")
  @join__implements(graph: B, interface: "I1")
  @join__type(graph: A)
  @join__type(graph: B) {
  s0: String @join__field(graph: B)
  s1: String @join__field(graph: A, external: true) @join__field(graph: B)
  o1: I1 @join__field(graph: A, provides: "s1")
}

type T1 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__implements(graph: C, interface: "I0")
  @join__type(graph: A, key: "s0")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "s0") {
  id: ID!
  s0: String @join__field(graph: B)
  o0: [T1] @join__field(graph: C)
  o1: I1 @join__field(graph: A)
}

interface I0
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  o0: [T1] @join__field(graph: A) @join__field(graph: C)
}

interface I1
  @join__type(graph: A)
  @join__type(graph: B)
  @context(name: "a__c")
  @context(name: "b__c") {
  s0: String
  s1: String
  o1: I1
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q1: [I0] @join__field(graph: C)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: T1 @join__field(graph: A)
}
"""


def schema_37() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T2 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id s1", resolvable: false)
  @join__type(graph: C, key: "id") {
  id: ID!
}

union U0
  @join__type(graph: A)
  @join__unionMember(graph: A, member: "T1")
  @join__unionMember(graph: A, member: "T2")
 = T1 | T2

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @context(name: "a__c")
  @context(name: "b__c")
  @context(name: "c__c") {
  q1: U0 @join__field(graph: A, type: "T2")
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: [T0] @join__field(graph: B)
}
"""


def schema_38() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

interface Node
  @join__type(graph: B)
  @join__type(graph: C) {
  id: ID!
}

union Mix
  @join__type(graph: C)
  @join__unionMember(graph: C, member: "T1")
  @join__unionMember(graph: C, member: "T2")
  @join__unionMember(graph: C, member: "T3")
 = T1 | T2 | T3

type T1 implements Node
  @join__implements(graph: B, interface: "Node")
  @join__implements(graph: C, interface: "Node")
  @join__type(graph: B)
  @join__type(graph: C, key: "id") {
  id: ID!
  a: String @join__field(graph: C)
}

type T3 implements Node
  @join__implements(graph: B, interface: "Node")
  @join__implements(graph: C, interface: "Node")
  @join__type(graph: B)
  @join__type(graph: C, key: "id") {
  id: ID!
  r: String @join__field(graph: B, requires: "a")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q2: [Mix] @join__field(graph: A, type: "[T2]") @join__field(graph: B, type: "[Node]", provides: "... on T1 { a }") @join__field(graph: C, type: "[Node]")
}
"""


def schema_39() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean, overrideLabel: String, contextArguments: [join__ContextArgument!]) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

input join__ContextArgument {
  name: String!
}

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

scalar join__FieldSet

scalar join__FieldValue

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY
  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

enum join__Graph {
  SOCIAL @join__graph(name: "social", url: "http://0.0.0.0:4200/social")
  USERS @join__graph(name: "users", url: "http://0.0.0.0:4200/users")
}

type Query @join__type(graph: SOCIAL) @join__type(graph: USERS) {
  me: Account @join__field(graph: SOCIAL)
}

type User implements Account @join__type(graph: USERS, key: "id") @join__implements(graph: USERS, interface: "Account") {
  id: ID!
  credits: Int! @join__field
}

interface Account @join__type(graph: SOCIAL, isInterfaceObject: true) @join__type(graph: USERS, key: "id") {
  id: ID!
}
"""


def schema_40() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.3", for: EXECUTION) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__field(
  graph: join__Graph
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

scalar join__FieldSet

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY
  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

enum join__Graph {
  CARD @join__graph(name: "card", url: "http://0.0.0.0:4200/card")
  PRODUCT @join__graph(name: "product", url: "http://0.0.0.0:4200/product")
}

type Query @join__type(graph: CARD) @join__type(graph: PRODUCT) {
  card: ProductCard @join__field(graph: CARD)
}

type ProductCard {
  components: [Component]
}

type ComponentA @join__type(graph: CARD) {
  product: Product
}

type ComponentB @join__type(graph: CARD) {
  product: Product
}

union Component @join__type(graph: CARD) @join__unionMember(graph: CARD, member: "ComponentA") @join__unionMember(graph: CARD, member: "ComponentB") @join__unionMember(graph: CARD, member: "ComponentC") = ComponentA | ComponentB | ComponentC
"""


def schema_41() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T0
  @join__type(graph: A, key: "s0")
  @join__type(graph: B, key: "o0 { id }")
  @join__type(graph: C, key: "id") {
  id: ID!
  s0: String @join__field(graph: B) @join__field(graph: C, external: true)
  s1: String @join__field(graph: B) @join__field(graph: C, external: true)
  o0: T0 @join__field(graph: C)
  o1: [T1!]! @join__field(graph: A, provides: "id") @join__field(graph: B, provides: "s1")
}

type T1
  @join__type(graph: A, key: "s0")
  @join__type(graph: B, key: "o0 { id }")
  @join__type(graph: C, key: "id") {
  id: ID!
  s0: String @join__field(graph: B) @join__field(graph: C, external: true)
  s1: String @join__field(graph: B) @join__field(graph: C, external: true)
  o0: T0 @join__field(graph: C)
  o1: [T1!]! @join__field(graph: A, provides: "id") @join__field(graph: B, provides: "s1")
  r0(p: Int): String @join__field(graph: A, requires: "o1 { s1 }")
}

union U0
  @join__type(graph: A)
  @join__type(graph: B)
  @join__unionMember(graph: A, member: "T0")
  @join__unionMember(graph: A, member: "T1")
  @join__unionMember(graph: A, member: "T2")
  @join__unionMember(graph: B, member: "T0")
  @join__unionMember(graph: B, member: "T1")
  @join__unionMember(graph: B, member: "T2")
 = T0 | T1 | T2

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q0: U0 @join__field(graph: A, provides: "... on T0 { s1 }")
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: [String] @join__field(graph: A)
}
"""


def schema_42() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
  D @join__graph(name: "d", url: "http://d")
}

type T1 implements I0 & I1
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__implements(graph: C, interface: "I0")
  @join__implements(graph: A, interface: "I1")
  @join__implements(graph: B, interface: "I1")
  @join__implements(graph: C, interface: "I1")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  s0: String @join__field(graph: B) @join__field(graph: C)
}

type T2 implements I1
  @join__implements(graph: A, interface: "I1")
  @join__implements(graph: C, interface: "I1")
  @join__implements(graph: D, interface: "I1")
  @join__type(graph: A, key: "s0")
  @join__type(graph: C, key: "s0")
  @join__type(graph: D, key: "id") {
  id: ID!
  s0: String @join__field(graph: A) @join__field(graph: C)
}

interface I1
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  s1: String @join__field(graph: B) @join__field(graph: C) @join__field(graph: D)
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  q0: [I1] @join__field(graph: B) @join__field(graph: C, type: "[T2]") @join__field(graph: D)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  m0: [T1] @join__field(graph: A) @join__field(graph: C, provides: "s0")
}
"""


def schema_43() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/join/v0.3", for: EXECUTION)
{
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

type Book implements Media
  @join__implements(graph: A, interface: "Media")
  @join__implements(graph: B, interface: "Media")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
{
  id: ID!
}

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY

  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

interface Media
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
}

type Movie implements Media
  @join__implements(graph: A, interface: "Media")
  @join__implements(graph: B, interface: "Media")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
{
  id: ID!
  length: Int
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  media: [Media] @join__field(graph: A, type: "[Book]") @join__field(graph: B, type: "[Media]")
}
"""


def schema_44() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

union Mix
  @join__type(graph: A)
  @join__unionMember(graph: A, member: "T3")
 = T3

type T3 implements Node
  @join__implements(graph: A, interface: "Node")
  @join__implements(graph: C, interface: "Node")
  @join__type(graph: A, key: "s")
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id") {
  id: ID!
  s: String
  sib: [Mix] @join__field(graph: B, type: "[T3]")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q3: [Mix] @join__field(graph: A, type: "[T3]") @join__field(graph: B, type: "[T3]") @join__field(graph: C, type: "[T3]")
}
"""


def schema_45() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
  mutation: Mutation
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T0 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__type(graph: A, key: "id") {
  id: ID!
  s0: String
  s1: String
  s2(p: Int): String @join__field(graph: A)
  o0: T0 @join__field(graph: A)
  o1: [I0!]! @join__field(graph: A)
  q: Query @join__field(graph: A)
}

type T1
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id s1")
  @join__type(graph: C, key: "id") {
  id: ID!
  s0: String
  s1: String @join__field(graph: B) @join__field(graph: C)
  s2(p: Int): String @join__field(graph: A, external: true) @join__field(graph: B) @join__field(graph: C)
  o0: T0 @join__field(graph: A)
  o1: [I0!]! @join__field(graph: A) @join__field(graph: B, provides: "s1")
}

interface I0
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id", isInterfaceObject: true)
  @join__type(graph: C, key: "id") {
  id: ID!
  s0: String @join__field(graph: B) @join__field(graph: C, override: "b")
  s1: String @join__field(graph: A, external: true) @join__field(graph: B)
  o0: T0 @join__field(graph: A, provides: "s0 s1")
  o1: [I0!]! @join__field(graph: A) @join__field(graph: B)
}

union U0
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__unionMember(graph: A, member: "T0")
  @join__unionMember(graph: A, member: "T1")
  @join__unionMember(graph: B, member: "T1")
  @join__unionMember(graph: C, member: "T1")
 = T0 | T1

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q0: U0 @join__field(graph: C, type: "T1")
  q1: [T1] @join__field(graph: A, provides: "id s0") @join__field(graph: B)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: [String] @join__field(graph: B)
  m1: T1 @join__field(graph: B) @join__field(graph: C)
  m2: T1 @join__field(graph: B)
  m3: [T0] @join__field(graph: A)
}
"""


def schema_46() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.3", for: EXECUTION) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__field(
  graph: join__Graph
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

scalar join__FieldSet

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY
  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

type Query @join__type(graph: A) @join__type(graph: B) {
  products: [Product] 
}

type Book implements Product @join__type(graph: A, key: "id") @join__type(graph: B, key: "id") @join__implements(graph: A, interface: "Product") {
  id: ID!
  dimensions: ProductDimension
}

type Magazine implements Product @join__type(graph: A, key: "id") @join__type(graph: B, key: "id") @join__implements(graph: A, interface: "Product") {
  id: ID!
  dimensions: ProductDimension
}

type ProductDimension @join__type(graph: A) @join__type(graph: B) {
  weight: Float @join__field(graph: B)
}

interface Product @join__type(graph: A) {
  dimensions: ProductDimension
}
"""


def schema_47() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """# Composed from subgraphs with hash: 753d6866862484ee27a265b4f2f2f9d4e0c97b03
schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION)
  @link(url: "https://specs.apollo.dev/context/v0.1", import: ["@context"], for: SECURITY)
{
  query: Query
}

directive @context(name: String!) repeatable on INTERFACE | OBJECT | UNION

directive @context__fromContext(field: context__ContextFieldValue) on ARGUMENT_DEFINITION

directive @join__directive(graphs: [join__Graph!], name: String!, args: join__DirectiveArguments) repeatable on SCHEMA | OBJECT | INTERFACE | FIELD_DEFINITION

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean, overrideLabel: String, contextArguments: [join__ContextArgument!]) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

type Accounts
  @join__type(graph: SUBGRAPH3, key: "id")
  @join__type(graph: SUBGRAPH4, key: "id")
{
  foo(randomInput: String): Foo @join__field(graph: SUBGRAPH3, contextArguments: [{context: "Subgraph3__retailCtx", name: "ctx_id5", type: "ID", selection: " { identifiers { id5 } }"}, {context: "Subgraph3__retailCtx", name: "ctx_mid", type: "ID", selection: " { mid }"}])
  id: ID!
}

type Customer
  @join__type(graph: SUBGRAPH2, key: "id")
  @join__type(graph: SUBGRAPH3, key: "id")
  @join__type(graph: SUBGRAPH4, key: "id", resolvable: false)
  @context(name: "Subgraph3__retailCtx")
  @context(name: "Subgraph4__widCtx")
{
  id: ID!
  identifiers: Identifiers @join__field(graph: SUBGRAPH2) @join__field(graph: SUBGRAPH3, external: true) @join__field(graph: SUBGRAPH4, external: true)
  mid: ID @join__field(graph: SUBGRAPH2) @join__field(graph: SUBGRAPH3, external: true)
  accounts: Accounts @join__field(graph: SUBGRAPH3) @join__field(graph: SUBGRAPH4)
}

type Foo
  @join__type(graph: SUBGRAPH3)
{
  id: ID
}

type Identifiers
  @join__type(graph: SUBGRAPH1, key: "id")
  @join__type(graph: SUBGRAPH2, key: "id")
  @join__type(graph: SUBGRAPH3, key: "id")
  @join__type(graph: SUBGRAPH4, key: "id", resolvable: false)
{
  id: ID!
  id5: ID @join__field(graph: SUBGRAPH2) @join__field(graph: SUBGRAPH3, external: true)
}

input join__ContextArgument {
  name: String!
}

scalar join__DirectiveArguments

scalar join__FieldSet

scalar join__FieldValue

enum join__Graph {
  SUBGRAPH1 @join__graph(name: "a", url: "none")
  SUBGRAPH2 @join__graph(name: "b", url: "none")
  SUBGRAPH3 @join__graph(name: "c", url: "none")
  SUBGRAPH4 @join__graph(name: "d", url: "none")
}

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY

  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

type Query
 
  @join__type(graph: SUBGRAPH2)
  @join__type(graph: SUBGRAPH3)
  @join__type(graph: SUBGRAPH4)
{
  customer: Customer 
}
"""


def schema_48() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T0
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "s0") {
  id: ID!
  s0: String @join__field(graph: B, override: "c", overrideLabel: "percent(100)")
  s1: String @join__field(graph: B, override: "c") @join__field(graph: C, external: true)
  r0: String @join__field(graph: C, requires: "s0")
}

type T2
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id") {
  id: ID!
  s0: Int @join__field(graph: A)
  q: Query
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q0: [T2] @join__field(graph: A)
  q1: [T0] @join__field(graph: B, provides: "s1")
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: [T2] @join__field(graph: A, provides: "s0") @join__field(graph: B, provides: "s0")
}
"""


def schema_49() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
}

type T1
  @join__type(graph: A, key: "id")
  @join__type(graph: A, key: "s1")
  @join__type(graph: B, key: "s0")
  @join__type(graph: C, key: "id") {
  id: ID!
  s0: String @join__field(graph: C)
  s1: String @join__field(graph: A, external: true) @join__field(graph: C)
  o1: [T1] @join__field(graph: B)
  r0: String @join__field(graph: B, requires: "o1 { ... on T1 { s0 } }")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  q1: [T1] @join__field(graph: A)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  m0: [String] @join__field(graph: A) @join__field(graph: C)
}
"""


def schema_50() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) @link(url: "https://specs.apollo.dev/context/v0.1", for: SECURITY) @link(url: "https://specs.apollo.dev/inaccessible/v0.2", for: SECURITY) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__field(
  graph: join__Graph
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

input join__ContextArgument {
  name: String!
}

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

scalar join__FieldSet

scalar join__FieldValue

directive @context(name: String!) repeatable on OBJECT | INTERFACE | UNION

directive @context__fromContext(field: context__ContextFieldValue) on ARGUMENT_DEFINITION

scalar context__ContextFieldValue

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY
  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

directive @inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ENUM | ENUM_VALUE | SCALAR | INPUT_OBJECT | INPUT_FIELD_DEFINITION | ARGUMENT_DEFINITION

enum join__Graph {
  A @join__graph(name: "a", url: "")
  B @join__graph(name: "b", url: "")
}

type Query @join__type(graph: A) @join__type(graph: B) {
  outer: Outer @join__field(graph: A)
}

type User implements Account @join__type(graph: A, key: "id") @join__implements(graph: A, interface: "Account") @context(name: "a__user") {
  id: ID!
  currency: String
  txs: [Transaction]
}

type Other implements Account @join__type(graph: A) @join__implements(graph: A, interface: "Account") @context(name: "a__user") {
  currency: String
}

type Outer @join__type(graph: A) @context(name: "a__outer") {
  code: String
  user: User
}

type Transaction @join__type(graph: A, key: "id") @join__type(graph: B, key: "id") {
  id: ID!
  base: Int @join__field(graph: A, external: true) @join__field(graph: B)
  amount(multiplier: Int): Int @join__field(
    graph: A
    contextArguments: [{context: "a__user", name: "code", type: "String", selection: " { currency }"}]
  )
  required(multiplier: Int): Int @join__field(
    graph: A
    requires: "base"
    contextArguments: [{context: "a__user", name: "code", type: "String", selection: " { currency }"}]
  )
  fromInterface: Int @join__field(
    graph: A
    contextArguments: [{context: "a__account", name: "code", type: "String", selection: " { currency }"}]
  )
  fromUnion: Int @join__field(
    graph: A
    contextArguments: [{context: "a__viewer", name: "code", type: "String", selection: " ... on User { currency } ... on Other { currency }"}]
  )
  multiple: Int @join__field(
    graph: A
    contextArguments: [{context: "a__user", name: "code", type: "String", selection: " { currency }"}, {context: "a__outer", name: "outer", type: "String", selection: " { code }"}]
  )
}

union Entry @join__type(graph: A) @join__unionMember(graph: A, member: "Transaction") @join__unionMember(graph: A, member: "Adjustment") = Transaction | Adjustment

union Viewer @join__type(graph: A) @join__unionMember(graph: A, member: "User") @join__unionMember(graph: A, member: "Other") @context(name: "a__viewer") = User | Other
"""


def schema_51() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
  D @join__graph(name: "d", url: "http://d")
}

type T0 implements I0
  @join__implements(graph: A, interface: "I0")
  @join__implements(graph: B, interface: "I0")
  @join__implements(graph: D, interface: "I0")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
  @join__type(graph: D, key: "id") {
  id: ID!
  s0: String @join__field(graph: A)
  s1: String @join__field(graph: D)
  o0: [I0] @join__field(graph: D)
  o1: T1 @join__field(graph: B, provides: "s0")
  r0: String @join__field(graph: A, requires: "s0 s1")
}

type T1 implements I0
  @join__implements(graph: B, interface: "I0")
  @join__type(graph: B, key: "id") {
  id: ID!
  s0: String
  o0: [I0]
}

interface I0
  @join__type(graph: A, key: "s0")
  @join__type(graph: B, key: "id")
  @join__type(graph: D, key: "id", resolvable: false) {
  id: ID!
  s0: String @join__field(graph: B) @join__field(graph: D)
  o0: [I0] @join__field(graph: D)
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  q1: [T0] @join__field(graph: D)
}

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D) {
  m0: [I1] @join__field(graph: D)
}
"""


def schema_52() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/join/v0.3", for: EXECUTION) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(
  graph: join__Graph
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(
  graph: join__Graph!
) repeatable on UNION

directive @link(
  url: String
) repeatable on SCHEMA

type Author @join__type(graph: B) {
  id: ID!
}

type Comment @join__type(graph: A, key: "id") @join__type(graph: B, key: "id") {
  id: ID!
  authorId: ID @join__field(graph: A) @join__field(graph: B, external: true)
  body: String! @join__field(graph: A)
}

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: "a", url: "")
  B @join__graph(name: "b", url: "")
}

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY

  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

type Post @join__type(graph: A, key: "id") @join__type(graph: B, key: "id") {
  id: ID!
  author: Author
    @join__field(graph: B, requires: "comments(limit: 3) { authorId }")
  comments(limit: Int!): [Comment] @join__field(graph: B)
}

type Query @join__type(graph: A) @join__type(graph: B) {
  feed: [Post] 
}
"""


def schema_53() -> String:
    """Return the supergraph.

    Returns:
        The text.
    """
    return """schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/join/v0.3", for: EXECUTION)
{
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

scalar join__FieldSet

enum join__Graph {
  B @join__graph(name: "b", url: "http://b")
  C @join__graph(name: "c", url: "http://c")
  D @join__graph(name: "d", url: "http://d")
}

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY

  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

type Product
  @join__type(graph: B, key: "id")
  @join__type(graph: C, key: "id")
  @join__type(graph: D, key: "id")
{
  id: ID!
  related: Product @join__field(graph: B)
  q: String @join__field(graph: C) @join__field(graph: D, external: true)
}

type Query
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D)
{
  topB: Product @join__field(graph: B)
}
"""
