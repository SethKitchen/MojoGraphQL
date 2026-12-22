<!--
Copyright (c) 2026 Seth Kitchen, PE
SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
-->

# Validation

`gql_validation` checks an executable document against a schema. It is a port of graphql-js 16.15.0 `src/validation` and `src/utilities/TypeInfo.ts`, and it needs `gql_language` and `gql_schema`. The four opt-in `@defer` and `@stream` rules are a port of graphql-js 17.1.0 (`a58e1fb9`).

## Validate

`gql_validation.validate` runs the validation rules over a document. The error messages, the locations and the order of the errors are the same as in graphql-js.

| Function | graphql-js | Result |
| --- | --- | --- |
| `validate(schema, document)` | `validate(schema, documentAST)` | `List[GraphQLError]` |
| `validate(schema, document, rules)` | `validate(schema, documentAST, rules)` | `List[GraphQLError]` |
| `validate(schema, document, rules, options)` | `validate(schema, documentAST, rules, options)` | `List[GraphQLError]` |
| `specified_rules()` | `specifiedRules` | `List[ValidationRule]` |
| `recommended_rules()` | `recommendedRules` | `List[ValidationRule]` |
| `incremental_rules()` | none | `List[ValidationRule]` |

The result is empty for a valid document. `validate` raises an `Error` when the schema is not valid. The message of the `Error` is the message of each schema error, joined by a blank line (`"\n\n"`).

```mojo
from gql_language.parser import parse
from gql_schema.build import build_schema
from gql_validation.validate import validate

var schema = build_schema("type Query { greeting: String }")
for error in validate(schema, parse("{ greting }")):
    print(error.message)  # Cannot query field "greting" on type "Query". Did you mean "greeting"?
```

### Options

`ValidationOptions` holds the options of `validate`.

| Field | graphql-js | Default | Effect |
| --- | --- | --- | --- |
| `max_errors` | `maxErrors` | 100 | The number of errors to keep. The next error becomes `Too many validation errors, error limit reached. Validation aborted.`, and the walk stops. |
| `assume_valid_schema` | none | `False` | Skip the check of the schema. |
| `hide_suggestions` | `hideSuggestions` | `False` | Leave `Did you mean` out of the messages. |

graphql-js keeps the result of the schema check on the schema object. graphql-js also does not check a schema that it built with `assumeValid`. A Mojo schema has no such cache. Set `assume_valid_schema` when you checked the schema before, or when you built it with `assume_valid`.

### Limits

A validation has two limits, as in graphql-js 16.15.0. When the validation spends one of them, it stops, and the last error is `Validation aborted.` with no location.

| Limit | Value | What uses it |
| --- | --- | --- |
| The work on fragments | 50,000 units | The rules that collect fragments, variables and the root fields of subscriptions |
| The comparisons of fields | 500,000 units | `OVERLAPPING_FIELDS_CAN_BE_MERGED` |

You cannot change the limits. A usual document uses a small part of them.

### Rules

A `ValidationRule` is a value, not a function. `ValidationRule.text()` gives the graphql-js name of the rule. `specified_rules()` gives the first 27 rules, in this order:

| `ValidationRule` | graphql-js rule |
| --- | --- |
| `EXECUTABLE_DEFINITIONS` | `ExecutableDefinitionsRule` |
| `UNIQUE_OPERATION_NAMES` | `UniqueOperationNamesRule` |
| `LONE_ANONYMOUS_OPERATION` | `LoneAnonymousOperationRule` |
| `SINGLE_FIELD_SUBSCRIPTIONS` | `SingleFieldSubscriptionsRule` |
| `KNOWN_TYPE_NAMES` | `KnownTypeNamesRule` |
| `FRAGMENTS_ON_COMPOSITE_TYPES` | `FragmentsOnCompositeTypesRule` |
| `VARIABLES_ARE_INPUT_TYPES` | `VariablesAreInputTypesRule` |
| `SCALAR_LEAFS` | `ScalarLeafsRule` |
| `FIELDS_ON_CORRECT_TYPE` | `FieldsOnCorrectTypeRule` |
| `UNIQUE_FRAGMENT_NAMES` | `UniqueFragmentNamesRule` |
| `KNOWN_FRAGMENT_NAMES` | `KnownFragmentNamesRule` |
| `NO_UNUSED_FRAGMENTS` | `NoUnusedFragmentsRule` |
| `POSSIBLE_FRAGMENT_SPREADS` | `PossibleFragmentSpreadsRule` |
| `NO_FRAGMENT_CYCLES` | `NoFragmentCyclesRule` |
| `UNIQUE_VARIABLE_NAMES` | `UniqueVariableNamesRule` |
| `NO_UNDEFINED_VARIABLES` | `NoUndefinedVariablesRule` |
| `NO_UNUSED_VARIABLES` | `NoUnusedVariablesRule` |
| `KNOWN_DIRECTIVES` | `KnownDirectivesRule` |
| `UNIQUE_DIRECTIVES_PER_LOCATION` | `UniqueDirectivesPerLocationRule` |
| `KNOWN_ARGUMENT_NAMES` | `KnownArgumentNamesRule` |
| `UNIQUE_ARGUMENT_NAMES` | `UniqueArgumentNamesRule` |
| `VALUES_OF_CORRECT_TYPE` | `ValuesOfCorrectTypeRule` |
| `PROVIDED_REQUIRED_ARGUMENTS` | `ProvidedRequiredArgumentsRule` |
| `VARIABLES_IN_ALLOWED_POSITION` | `VariablesInAllowedPositionRule` |
| `OVERLAPPING_FIELDS_CAN_BE_MERGED` | `OverlappingFieldsCanBeMergedRule` |
| `UNIQUE_INPUT_FIELD_NAMES` | `UniqueInputFieldNamesRule` |
| `MAX_INTROSPECTION_DEPTH` | `MaxIntrospectionDepthRule`, the one rule of `recommendedRules` |

Two custom rules of graphql-js are not in `specified_rules()`. Give them in the rule list to use them.

| `ValidationRule` | graphql-js rule |
| --- | --- |
| `NO_DEPRECATED_CUSTOM` | `NoDeprecatedCustomRule` |
| `NO_SCHEMA_INTROSPECTION_CUSTOM` | `NoSchemaIntrospectionCustomRule` |

### The `@defer` and `@stream` rules

Four rules check `@defer` and `@stream`. They are a port of graphql-js 17.1.0, and they are not in `specified_rules()`. To use them, add `incremental_rules()` to the rule list:

```mojo
from gql_validation.rules import incremental_rules, specified_rules
from gql_validation.validate import validate

var rules = specified_rules()
rules.extend(incremental_rules())
var errors = validate(schema, document, rules)
```

You can also give one rule alone, such as `[ValidationRule.STREAM_DIRECTIVE_ON_LIST_FIELD]`.

| `ValidationRule` | graphql-js rule | The rule reports |
| --- | --- | --- |
| `DEFER_STREAM_DIRECTIVE_ON_ROOT_FIELD` | `DeferStreamDirectiveOnRootFieldRule` | A `@defer` in the root selection set of a mutation or a subscription, and a `@stream` on a root field of a mutation or a subscription. The message names the operation type. |
| `DEFER_STREAM_DIRECTIVE_ON_VALID_OPERATIONS` | `DeferStreamDirectiveOnValidOperationsRule` | A `@defer` or `@stream` in the selections of a subscription, or in a fragment that a subscription spreads. An `if` argument of `false` or of a variable stops the error. A selection that `@skip` or `@include` removes is not checked. |
| `DEFER_STREAM_DIRECTIVE_LABEL` | `DeferStreamDirectiveLabelRule` | A `label` argument that is not a static string or `null`, and a label that two directives use. |
| `STREAM_DIRECTIVE_ON_LIST_FIELD` | `StreamDirectiveOnListFieldRule` | A `@stream` on a field whose type is not a list or a non-null list. |

The rules find the directives by the names `defer` and `stream`. `@defer` and `@stream` are not specified directives, so a schema must define them for `KNOWN_DIRECTIVES`. graphql-js 17.1.0 defines them so:

```graphql
directive @defer(if: Boolean! = true, label: String) on FRAGMENT_SPREAD | INLINE_FRAGMENT

directive @stream(initialCount: Int! = 0, if: Boolean! = true, label: String) on FIELD
```

`DEFER_STREAM_DIRECTIVE_ON_ROOT_FIELD` and `DEFER_STREAM_DIRECTIVE_ON_VALID_OPERATIONS` start at each operation. They walk its selections and the fragments that it spreads, in any order in the document. An error of `DEFER_STREAM_DIRECTIVE_ON_VALID_OPERATIONS` has the location of the directive, and then the locations of the fragment spreads that lead to it, the nearest first.

graphql-js runs all rules in one walk of the document. At each node, `TypeInfo` enters the node, and then each rule sees it in the order of the list. This port does the same walk, so the errors come in the same order. Before the walk, `validate` makes a table of the rules that handle each node kind. A node calls only those rules.

## TypeInfo

`gql_validation.type_info.TypeInfo` tracks the schema types at each node of a walk. Call `enter` on entry to each node and `leave` on exit, as graphql-js `visitWithTypeInfo` does.

| Method | graphql-js | Result |
| --- | --- | --- |
| `TypeInfo(schema)` | `new TypeInfo(schema)` | A walk from a document |
| `TypeInfo(schema, initial_type)` | `new TypeInfo(schema, initialType)` | A walk from a node of a type |
| `enter(schema, document, node)` | `enter(node)` | Updates the stacks |
| `leave(document, node)` | `leave(node)` | Updates the stacks |
| `get_type()` | `getType()` | `TypeRef` |
| `get_parent_type()` | `getParentType()` | A type index |
| `get_input_type()` | `getInputType()` | `TypeRef` |
| `get_parent_input_type()` | `getParentInputType()` | `TypeRef` |
| `get_field_def()` | `getFieldDef()` | A field index, or a meta field |
| `get_default_value()` | `getDefaultValue()` | The input value that holds the default value, or -1 |
| `get_directive()` | `getDirective()` | A directive index |
| `get_argument()` | `getArgument()` | An input value index, or `TYPE_NAME_META_ARGUMENT` |
| `get_enum_value()` | `getEnumValue()` | An enum value index |

`NO_TYPE_REF`, `NO_TYPE`, `NO_FIELD` and `NO_ARGUMENT` are the graphql-js `undefined`. `is_defined(type)` tells if a `TypeRef` names a type. The meta fields are `TYPENAME_META_FIELD`, `SCHEMA_META_FIELD` and `TYPE_META_FIELD`. `field_type` and `argument_type` give their types.

The module also has `type_from_ast(schema, document, node)`, the port of graphql-js `typeFromAST`. `has_default_value(schema, holder)` tells if the coerced default value of an input value is defined.

## ValidationContext

`gql_validation.context.ValidationContext` holds what the rules share during one validation. It is a port of graphql-js `ValidationContext`.

| Method | graphql-js | Result |
| --- | --- | --- |
| `report_error(document, message, node)` | `reportError` | Adds an error at a node |
| `report_error_nodes(document, message, nodes)` | `reportError` | Adds an error at each node |
| `keep_error(error)` | `reportError(error)` | Adds an error that is already made |
| `get_fragment(document, name)` | `getFragment(name)` | The last fragment definition with the name |
| `get_fragment_spreads(document, selection_set)` | `getFragmentSpreads(node)` | `List[Int]` of spread nodes |
| `get_recursively_referenced_fragments(document, operation)` | `getRecursivelyReferencedFragments(operation)` | `List[Int]` of fragment definitions |
| `get_recursively_referenced_fragments_for_operations(document, operations)` | `getRecursivelyReferencedFragmentsForOperations(operations)` | `List[Int]` of fragment definitions |
| `get_variable_usages(schema, document, definition)` | `getVariableUsages(node)` | `List[VariableUsage]` |
| `get_recursive_variable_usages(schema, document, operation)` | `getRecursiveVariableUsages(operation)` | `List[VariableUsage]` |

## Differences from graphql-js

- `validate` checks the schema on each call, unless `assume_valid_schema` is set. graphql-js keeps the result on the schema.
- When the fragment spreads of a document chain deeper than `MAX_SPREAD_DEPTH` (500), `validate` returns one error, `Fragment spreads are nested deeper than 500 levels.`, and runs no rule. Several rules follow a spread with a call, and Mojo has no stack overflow that a caller can catch. graphql-js has no such limit.
- A rule that is in the list more than once runs once.
- `validate` takes no `TypeInfo`, and `TypeInfo` has no `getFieldDefFn`. A rule is a value, so there are no custom rule functions.
- When `@skip` or `@include` on a subscription field has a missing or invalid `if`, graphql-js throws a `GraphQLError`. `validate` raises an `Error` with the same message, but with no location.
- `ValuesOfCorrectTypeRule` reads an `Int` literal of 20 or more digits as out of range, as graphql-js does. It does not use `gql_schema.values.parse_literal` for such a literal, because that function cannot read it.
- `FieldsOnCorrectTypeRule` sorts its suggestions as the V8 `Array.prototype.sort` does for up to 64 items. The comparison of graphql-js is not transitive, so the order depends on the sort. For more than 64 items, the order is the same only when the comparison is consistent.
- `OverlappingFieldsCanBeMergedRule` sorts equal fields into classes and compares each pair of classes once. The errors are the same as in graphql-js, but the rule does less work for many equal fields. The fields that it does not compare also count against the limit.
- `TypeInfo.get_default_value` gives the input value that holds the default value, not the coerced value.
- graphql-js 17.1.0 puts the four `@defer` and `@stream` rules in `specifiedRules`, after `UniqueDirectivesPerLocationRule`. Here they are not in `specified_rules()`, because the other rules are a port of graphql-js 16.15.0. Add `incremental_rules()` to the rule list to use them. `incremental_rules()` has no graphql-js equivalent.
