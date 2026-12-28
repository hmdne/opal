# frozen_string_literal: true

require 'opal/nodes/call'

module Opal
  module Nodes
    class CallNode
      Specialization = Struct.new(:arities, :block_arity, :guard, :body)

      def self.specializations
        @specializations ||= {}
      end

      # Match the Ruby call shape at compile time. At runtime, check the
      # original implementation and any extra guard before entering the body.
      # Return from the body on success; fall through for ordinary dispatch.
      def self.specialize(*names, arity:, block: nil, guard: nil, &body)
        rule = Specialization.new(Array(arity), block, guard, body)
        names.each { |name| specializations[name] = rule }
      end

      specialize :send, :__send__, arity: 1..4, guard: :string_name do |name, *args|
        line 'const target = ', receiver_reference, send_lookup(name), ';'
        line 'if (target) return target.call(', *forwarded(args), ');'
      end

      specialize :map, :collect, arity: 0, block: 1, guard: :array_receiver do |block|
        line 'const result = [];'
        each_element { line 'result[i] = ', block, '($recv[i]);' }
        line 'return result;'
      end

      specialize :each, arity: 0, block: 1, guard: :array_receiver do |block|
        each_element { line block, '($recv[i]);' }
        line 'return ', receiver_reference, ';'
      end

      specialize :catch, arity: 1, block: 0..1, guard: :truthy_tag do |tag, block|
        line 'try {'
        indent { line 'return ', block, '(', tag, ');' }
        line '} catch (error) {'
        # Let the original catch match the tag and restore $! without
        # running the user's block a second time.
        indent do
          line "return $with_block($method, '$catch', () => { throw error; }).call(", receiver_reference, ', ', tag, ');'
        end
        line '}'
      end

      private

      # The block can append or remove elements during iteration.
      def each_element(&body)
        line 'for (let i = 0; i < $recv.length; i++) {'
        indent(&body)
        line '}'
      end

      def send_lookup(name)
        key = name.sexp
        if %i[sym str].include?(key.type) && known_string?(key) && valid_name?("$#{key.children.first}")
          compiler.fragment(".$#{key.children.first}", scope, key)
        else
          helper :jsid
          compiler.fragment("[$jsid(#{name.code})]", scope, key)
        end
      end

      def receiver_reference
        compiler.fragment('$recv', scope, receiver_sexp)
      end

      def forwarded(args)
        [receiver_reference, *args.flat_map { |arg| [', ', arg] }]
      end

      def specialization
        rule = CallNode.specializations[meth]
        return unless rule && compiler.specialize_calls?
        return if splat? || @with_writer_temp
        return unless rule.arities.include?(arglist.children.size)

        rule if matches_block?(rule.block_arity)
      end

      # Only direct calls to these blocks agree with yield1. Leave argument
      # unpacking, optional parameters and explicit block passes to the runtime.
      def matches_block?(arity)
        return !iter unless arity
        return false unless iter&.type == :iter

        args = iter.meta[:original_args]
        Array(arity).include?(args.children.size) && args.children.all? { |arg| arg.type == :arg } &&
          !IterNode.has_trailing_comma_in_args?(args)
      end

      # Keep the original expressions outside the function: each runs once,
      # in order, in the caller's scope (including await and nonlocal exits).
      def compile_specialization(rule)
        helper :builtins
        push dce_use(meth)
        args = arglist.children.map.with_index { |arg, i| compiler.fragment("$arg#{i}", scope, arg) }
        if iter
          helper :with_block
          block = compiler.fragment('$block', scope, iter)
        end

        params = ['$recv', *args.map(&:code)]
        params << '$block' if block
        push "((#{params.join(', ')}) => {"
        indent do
          line 'const $method = ', receiver_reference, "#{method_jsid};"
          compile_guarded_body(rule, args, block)
          compile_fallback(args, block)
        end
        line '})('
        compile_receiver
        push ', ', expr(arglist) unless args.empty?
        push ', ', process(iter, :block) if block
        push ')'
      end

      # Skip proven value checks. Even a literal can have a redefined
      # method, so the method identity check stays in both cases.
      def value_guard(guard)
        case guard
        when :array_receiver
          'Array.isArray($recv)' unless known_array?(receiver_sexp)
        when :string_name
          'typeof $arg0 === "string"' unless known_string?(arglist.children.first)
        when :truthy_tag
          'Opal.truthy($arg0)' unless known_truthy?(arglist.children.first)
        else
          guard
        end
      end

      def compile_guarded_body(rule, args, block)
        condition = "$method && $method === $builtins#{method_jsid}"
        guard = value_guard(rule.guard)
        condition += " && #{guard}" if guard

        line "if (#{condition}) {"
        indent { instance_exec(*args, *block, &rule.body) }
        line '}'
      end

      def compile_fallback(args, block)
        if block
          line "return $with_block($method, '$#{meth}', ", block, ').call(', *forwarded(args), ');'
        else
          line 'return $method.call(', *forwarded(args), ');'
        end
      end
    end
  end
end
