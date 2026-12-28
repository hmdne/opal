# Opal Compiler

Opal is a source to source compiler. It accepts ruby code as a string and
generates javascript code which can be run in any environment. Generated
code relies on the opal runtime which provides the class system and some
other runtime helpers.

## Compiler stages

The compiler can be broken down into 3 separate stages:

* lexing + parsing
* code generation

### Lexer/Parser

The [opal parser][parser] relies on the `parser` gem, see debug/development documentation there to know more about its internals: https://whitequark.github.io/parser/.

### Code generation

The [opal compiler][compiler] takes these sexps from the parser
and generates ruby code from them. Each type of sexp has [its own node type][base-node]
used to generate javascript. Each node creates an array of one or more
[fragments][fragments] which are the concatenated together to
form the final javascript. Fragments are used as they contain the generated
code as well as a reference back to the original sexp which is useful for
generating source maps afterwards.

### Guarded calls

`CallNode` can emit a faster implementation of a core method alongside the
ordinary call. For example, `order.send(:price, tax)` can look up `$price`
directly. If `order` overrides `send`, the generated code calls that override.
Pass `specialize_calls: false` to the compiler to disable these rules.

Rules live in `lib/opal/nodes/call/specializations.rb`. Here is a simplified
rule for `send` with just a method name:

```ruby
specialize :send, arity: 1, guard: :string_name do |name|
  line 'const target = ', receiver_reference, send_lookup(name), ';'
  line 'if (target) return target.call(', receiver_reference, ');'
end
```

`arity` matches the number of Ruby arguments at compile time. The rule
receives `Opal::Fragment` references to them. Pass these to `line` or
`push` separately so their Ruby locations survive in the source map.
The emitter evaluates the receiver (`$recv`) and arguments (`$arg0`,
`$arg1`, …) once, in order.
It checks the method against the original function saved in `Opal.builtins`
when corelib defined it, then tests the rule's `guard`. Return a value to
finish the call. Falling through invokes the original dispatch path with
the same values, so a missing target still reaches `method_missing`.
Refinements, splats and explicit block passes bypass these rules.

Use `block: 1` for a literal block with one plain parameter:

```ruby
specialize :each, arity: 0, block: 1, guard: :array_receiver do |block|
  each_element { line block, '($recv[i]);' }
  line 'return ', receiver_reference, ';'
end
```

`each_element` checks the current array length on every iteration, so a
block can add or remove elements. The block is compiled once. Both the
loop and the fallback use it with its original metadata. Blocks that need
argument unpacking, such as `|first,|`, keep the usual `yield` behavior.

`block: 0..1` accepts either no parameters or one plain parameter. The
`catch` rule uses this for `catch(tag) { ... }`. It calls the block
directly for a truthy tag. If the block throws, a replacement block
rethrows the same exception inside `Kernel#catch`. This keeps tag matching
and restoration of `$!` in corelib and runs the user's block only once.

### Local type propagation

The named guards `:array_receiver`, `:string_name` and `:truthy_tag` emit
runtime checks only when the compiler cannot prove the property. For example:

```ruby
def prices(*items)
  items.map { |item| item.send(:price) }
end
```

`items` is a rest array and `:price` becomes a JavaScript string. The compiler
can omit `Array.isArray` and `typeof` here. It still checks the implementations
of `map` and `send` so overrides work. A JavaScript string used as a rule's
`guard` is always emitted as written.

`LocalTypes` tracks each local read separately. After a branch it keeps only
facts shared by both exits. It repeats loop analysis until the facts at the
loop head hold across iterations. Blocks can escape, so they inherit no local
facts. A block writing locals, `binding`, `eval`, inline JavaScript or
unsupported control flow disables local inference for the enclosing scope.

With `inline_operators` enabled, two known numbers can use native arithmetic
and comparisons. A known array can supply a single splat directly to a call;
an explicit block pass still needs a copy because evaluating it can change
the array before the call.

[parser]: https://github.com/opal/opal/tree/master/lib/opal/parser.rb
[compiler]: https://github.com/opal/opal/tree/master/lib/opal/compiler.rb
[fragments]: https://github.com/opal/opal/tree/master/lib/opal/fragment.rb
[base-node]: https://github.com/opal/opal/tree/master/lib/opal/nodes/base.rb
