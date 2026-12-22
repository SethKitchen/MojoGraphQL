# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan tests with a supergraph of their own, ported from Hive Router
`0.6.2` `query_planner/tests/mutations.rs`.

Each plan is the text that Hive Router gives for the same supergraph and
operation.
"""

from _plan_harness import _plan
from std.testing import TestSuite, assert_equal


def test_mutation_field_waits_for_entity_fetch_of_the_field_before() raises:
    var sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) {
    ping: Boolean @join__field(graph: A)
}
type Mutation @join__type(graph: B) {
    first: Boolean
    second: Order
    third: Boolean
}
type Order @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    total: Int @join__field(graph: A)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """mutation {
  first
  second {
    total
  }
  third
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\") {
      mutation {
        first
        second {
          __typename
          id
        }
      }
    },
    Flatten(path: \"second\") {
      Fetch(service: \"a\") {
        {
          ... on Order {
            __typename
            id
          }
        } =>
        {
          ... on Order {
            total
          }
        }
      },
    },
    Fetch(service: \"b\") {
      mutation {
        third
      }
    },
  },
},""",
    )


def test_mutation_key_does_not_jump_between_subgraphs() raises:
    var sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) {
    ping: Boolean @join__field(graph: A)
}
type Mutation @join__type(graph: A, key: \"__typename\") @join__type(graph: B, key: \"__typename\") {
    createOrder: Order
}
type Order @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\", resolvable: false) {
    id: ID!
    total: Int @join__field(graph: A)
    eta: String @join__field(graph: B)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """mutation {
  createOrder {
    total
    eta
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\") {
      mutation {
        createOrder {
          __typename
          id
          eta
        }
      }
    },
    Flatten(path: \"createOrder\") {
      Fetch(service: \"a\") {
        {
          ... on Order {
            __typename
            id
          }
        } =>
        {
          ... on Order {
            total
          }
        }
      },
    },
  },
},""",
    )


def test_shareable_mutation_field_between_fields_of_one_subgraph() raises:
    var sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) {
    ping: Boolean @join__field(graph: A)
}
type Mutation @join__type(graph: A) @join__type(graph: B) {
    first: Boolean @join__field(graph: B)
    second: Order
    third: Boolean @join__field(graph: B)
}
type Order @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    total: Int @join__field(graph: A)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """mutation {
  first
  second {
    total
  }
  third
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\") {
      mutation {
        first
      }
    },
    Fetch(service: \"a\") {
      mutation {
        second {
          total
        }
      }
    },
    Fetch(service: \"b\") {
      mutation {
        third
      }
    },
  },
},""",
    )


def test_shareable_mutation_field_in_conditional_fragment_runs_once() raises:
    var sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
    C @join__graph(name: \"c\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) @join__type(graph: C) {
    ping: Boolean @join__field(graph: A)
}
type Mutation @join__type(graph: A) @join__type(graph: B) @join__type(graph: C) {
    createOrder: Order @join__field(graph: A) @join__field(graph: B)
    cancelOrder: Boolean @join__field(graph: C)
}
type Order @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    total: Int @join__field(graph: A)
    eta: String @join__field(graph: B)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """mutation($run: Boolean!) {
  ... on Mutation @include(if: $run) {
    createOrder {
      total
      eta
    }
    cancelOrder
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\", if: $run) {
      mutation ($run:Boolean!) {
        ... on Mutation @include(if: $run) {
          createOrder {
            __typename
            total
            id
          }
        }
      }
    },
    Flatten(path: \"|[Mutation].createOrder\") {
      Fetch(service: \"b\", if: $run) {
        {
          ... on Order {
            __typename
            id
          }
        } =>
        {
          ... on Order {
            eta
          }
        }
      },
    },
    Fetch(service: \"c\", if: $run) {
      mutation ($run:Boolean!) {
        ... on Mutation @include(if: $run) {
          cancelOrder
        }
      }
    },
  },
},""",
    )


def test_shareable_mutation_field_runs_once() raises:
    var sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) {
    ping: Boolean @join__field(graph: A)
}
type Mutation @join__type(graph: A) @join__type(graph: B) {
    createOrder: Order
}
type Order @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    total: Int @join__field(graph: A)
    eta: String @join__field(graph: B)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """mutation {
  createOrder {
    total
    eta
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation {
        createOrder {
          __typename
          total
          id
        }
      }
    },
    Flatten(path: \"createOrder\") {
      Fetch(service: \"b\") {
        {
          ... on Order {
            __typename
            id
          }
        } =>
        {
          ... on Order {
            eta
          }
        }
      },
    },
  },
},""",
    )
    assert_equal(
        _plan(
            sdl,
            """mutation {
  createOrder {
    id
    eta
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"b\") {
    mutation {
      createOrder {
        id
        eta
      }
    }
  },
},""",
    )


def test_shareable_mutation_field_picks_subgraph_by_whole_plan() raises:
    var sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
    C @join__graph(name: \"c\", url: \"\")
    D @join__graph(name: \"d\", url: \"\")
    E @join__graph(name: \"e\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) @join__type(graph: C) @join__type(graph: D) @join__type(graph: E) {
    ping: Boolean @join__field(graph: A)
}
type Mutation @join__type(graph: A) @join__type(graph: B) {
    createOrder: Order
}
type Order
    @join__type(graph: A, key: \"id\", resolvable: false)
    @join__type(graph: B, key: \"id\", resolvable: false)
    @join__type(graph: C, key: \"id\")
    @join__type(graph: D, key: \"code\")
    @join__type(graph: E, key: \"id\")
    @join__type(graph: E, key: \"code\")
{
    id: ID! @join__field(graph: A) @join__field(graph: B) @join__field(graph: C) @join__field(graph: E)
    code: ID! @join__field(graph: D) @join__field(graph: E)
    x: Int @join__field(graph: A) @join__field(graph: D)
    l1: Int @join__field(graph: B) @join__field(graph: C)
    l2: Int @join__field(graph: B) @join__field(graph: C)
    l3: Int @join__field(graph: B) @join__field(graph: C)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """mutation {
  createOrder {
    x
    l1
    l2
    l3
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation {
        createOrder {
          __typename
          x
          id
        }
      }
    },
    Flatten(path: \"createOrder\") {
      Fetch(service: \"c\") {
        {
          ... on Order {
            __typename
            id
          }
        } =>
        {
          ... on Order {
            l1
            l2
            l3
          }
        }
      },
    },
  },
},""",
    )


def test_shareable_mutation_fields_stay_in_one_fetch() raises:
    var sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) {
    ping: Boolean @join__field(graph: A)
}
type Mutation @join__type(graph: A) @join__type(graph: B) {
    createOrder: Order
    cancelOrder(id: ID): Boolean
}
type Order @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    total: Int
    customer: Customer @join__field(graph: B)
}
type Customer @join__type(graph: B) {
    name: String
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """mutation {
  createOrder {
    id
    total
    customer {
      name
    }
  }
  cancelOrder(id: 1)
}""",
        ),
        """QueryPlan {
  Fetch(service: \"b\") {
    mutation {
      createOrder {
        id
        total
        customer {
          name
        }
      }
      cancelOrder(id: 1)
    }
  },
},""",
    )
    assert_equal(
        _plan(
            sdl,
            """mutation {
  cancelOrder(id: 1)
  createOrder {
    id
    total
    customer {
      name
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"b\") {
    mutation {
      cancelOrder(id: 1)
      createOrder {
        id
        total
        customer {
          name
        }
      }
    }
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
