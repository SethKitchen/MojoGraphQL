# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan snapshot tests.

Ports the tests of Hive Router `0.6.2`
`query_planner/tests/provides.rs`. Each test plans an
operation and compares the plan with the upstream `Display` snapshot.
"""

from _fixtures import provides_narrowed_nested
from _fixtures import provides_missing_external_entry
from _fixtures import provides_typename_union
from _fixtures import simple_provides
from _fixtures import nested_provides
from _fixtures import provides_on_union
from _fixtures import provides_on_interface
from _fixtures import provides_typename
from _fixtures import provides_typename_nested
from _fixtures import provides_typename_list
from _fixtures import provides_typename_interface
from _plan_harness import _plan
from gql_router.graph import PlannerOverrideContext
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
)


def test_simple_provides() raises:
    assert_equal(
        _plan(
            simple_provides.sdl(),
            """
        query {
          products {
            reviews {
              author {
                username
              }
            }
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        products {
          __typename
          upc
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"reviews\") {
        {
          ... on Product {
            __typename
            upc
          }
        } =>
        {
          ... on Product {
            reviews {
              author {
                username
              }
            }
          }
        }
      },
    },
  },
},""",
    )


def test_nested_provides() raises:
    assert_equal(
        _plan(
            nested_provides.sdl(),
            """
        query {
          products {
            id
            categories {
              id
              name
            }
          }
        }""",
        ),
        """QueryPlan {
  Fetch(service: \"category\") {
    {
      products {
        id
        categories {
          name
          id
        }
      }
    }
  },
},""",
    )


def test_provides_on_union() raises:
    assert_equal(
        _plan(
            provides_on_union.sdl(),
            """
        query {
          media {
            ... on Book {
              id
              title
            }
            ... on Movie {
              id
            }
          }
        }""",
        ),
        """QueryPlan {
  Fetch(service: \"b\") {
    {
      media {
        __typename
        ... on Book {
          id
          title
        }
        ... on Movie {
          id
        }
      }
    }
  },
},""",
    )
    assert_equal(
        _plan(
            provides_on_union.sdl(),
            """
        query {
          media {
            ... on Book {
              id
              title
            }
            ... on Movie {
              id
              title
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\") {
      {
        media {
          __typename
          ... on Book {
            id
            title
          }
          ... on Movie {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"media.@|[Movie]\") {
      Fetch(service: \"c\") {
        {
          ... on Movie {
            __typename
            id
          }
        } =>
        {
          ... on Movie {
            title
          }
        }
      },
    },
  },
},""",
    )


def test_provides_on_interface_1_test() raises:
    assert_equal(
        _plan(
            provides_on_interface.sdl(),
            """
          query {
            media {
              id
              animals {
                id
                name
              }
            }
          }""",
        ),
        """QueryPlan {
  Fetch(service: \"b\") {
    {
      media {
        __typename
        id
        ... on Book {
          animals {
            __typename
            id
            name
          }
        }
      }
    }
  },
},""",
    )


def test_provides_fieldset_with_typename() raises:
    assert_equal(
        _plan(
            provides_typename.sdl(),
            """
        query {
          holder {
            item {
              __typename
              label
            }
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"provider\") {
    {
      holder {
        item {
          __typename
          label
        }
      }
    }
  },
},""",
    )


def test_provides_fieldset_with_nested_typename() raises:
    assert_equal(
        _plan(
            provides_typename_nested.sdl(),
            """
        query {
          holder {
            item {
              __typename
              nested {
                __typename
                label
              }
            }
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"provider\") {
    {
      holder {
        item {
          __typename
          nested {
            __typename
            label
          }
        }
      }
    }
  },
},""",
    )


def test_provides_fieldset_with_typename_on_list() raises:
    assert_equal(
        _plan(
            provides_typename_list.sdl(),
            """
        query {
          holder {
            items {
              __typename
              label
            }
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"provider\") {
    {
      holder {
        items {
          __typename
          label
        }
      }
    }
  },
},""",
    )


def test_provides_fieldset_with_typename_on_interface() raises:
    assert_equal(
        _plan(
            provides_typename_interface.sdl(),
            """
        query {
          book {
            animals {
              __typename
              ... on Dog {
                __typename
                name
              }
            }
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      book {
        animals {
          __typename
          ... on Dog {
            __typename
            name
          }
        }
      }
    }
  },
},""",
    )


def test_provides_on_interface_2_test() raises:
    assert_equal(
        _plan(
            provides_on_interface.sdl(),
            """
          query {
            media {
              id
              animals {
                id
                name
                ... on Cat {
                  age
                }
              }
            }
          }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\") {
      {
        media {
          __typename
          id
          ... on Book {
            animals {
              __typename
              ... on Cat {
                __typename
                id
                name
              }
              ... on Dog {
                id
                name
              }
            }
          }
        }
      }
    },
    Flatten(path: \"media|[Book].animals.@|[Cat]\") {
      Fetch(service: \"c\") {
        {
          ... on Cat {
            __typename
            id
          }
        } =>
        {
          ... on Cat {
            age
          }
        }
      },
    },
  },
},""",
    )


def test_provides_external_union_field_with_typename() raises:
    assert_equal(
        _plan(
            provides_typename_union.sdl(),
            """
        query {
          holder {
            media {
              __typename
              ... on Book {
                title
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Fetch(service: \"provider\") {
    {
      holder {
        media {
          __typename
          ... on Book {
            title
          }
        }
      }
    }
  },
},""",
    )


def test_provided_field_missing_from_the_subgraph_and_a_field_under_it_get_aliases() raises:
    assert_equal(
        _plan(
            provides_missing_external_entry.sdl(),
            """{ media { ... on Book { extras { ... on Print { x } } } ... on Movie { extras { ... on Print { x } ... on Film { x } } } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"shelf\") {
    {
      media {
        __typename
        ... on Book {
          extras {
            __typename
            ... on Print {
              ...a
            }
          }
        }
        ... on Movie {
          _internal_qp_alias_0: extras {
            __typename
            ... on Print {
              ...a
            }
            ... on Film {
              _internal_qp_alias_0: x
            }
          }
        }
      }
    }
    fragment a on Print {
      x
    }
  },
},""",
    )


def test_provided_field_missing_from_the_subgraph_gets_an_alias() raises:
    assert_equal(
        _plan(
            provides_missing_external_entry.sdl(),
            """{ media { ... on Book { title } ... on Movie { title } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"shelf\") {
    {
      media {
        __typename
        ... on Book {
          title
        }
        ... on Movie {
          _internal_qp_alias_0: title
        }
      }
    }
  },
},""",
    )


def test_provided_field_missing_from_the_subgraph_stays_one_field() raises:
    assert_equal(
        _plan(
            provides_missing_external_entry.sdl(),
            """query ($show: Boolean!) { media { ... on Movie { details { x } details @include(if: $show) { y } } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"shelf\") {
    query ($show:Boolean!) {
      media {
        __typename
        ... on Movie {
          details {
            x
          }
          details @include(if: $show) {
            y
          }
        }
      }
    }
  },
},""",
    )
    assert_equal(
        _plan(
            provides_missing_external_entry.sdl(),
            """query ($show: Boolean!) { media { ... on Book { details { x } } ... on Movie { details { x } details @include(if: $show) { y } } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"shelf\") {
    query ($show:Boolean!) {
      media {
        __typename
        ... on Book {
          details {
            ...a
          }
        }
        ... on Movie {
          _internal_qp_alias_0: details {
            ...a
          }
          _internal_qp_alias_0: details @include(if: $show) {
            y
          }
        }
      }
    }
    fragment a on Details {
      x
    }
  },
},""",
    )


def test_provides_through_a_field_narrowed_in_that_subgraph() raises:
    assert_equal(
        _plan(
            provides_narrowed_nested.sdl(),
            """{ shelf { item { title } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      shelf {
        item {
          __typename
          ... on Book {
            title
          }
        }
      }
    }
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
