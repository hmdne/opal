# frozen_string_literal: true

require 'opal/nodes/call'

module Opal
  module Nodes
    class CallNode
      Specialization = Struct.new(:arities, :guard, :body)

      def self.specializations
        @specializations ||= {}
      end

      # Match the Ruby call shape at compile time. At runtime, check the
      # original implementation and any extra guard before entering the body.
      # Return from the body on success; fall through for ordinary dispatch.
      def self.specialize(*names, arity:, guard: nil, &body)
        rule = Specialization.new(Array(arity), guard, body)
        names.each { |name| specializations[name] = rule }
      end

      specialize :send, :__send__, arity: 1..4, guard: 'typeof $arg0 === "string"' do |name, *args|
        line 'const target = ', receiver_reference, send_lookup(name), ';'
        line 'if (target) return target.call(', *forwarded(args), ');'
      end

      private

      def send_lookup(name)
        key = name.sexp
        if %i[sym str].include?(key.type) && valid_name?("$#{key.children.first}")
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
        return if iter || splat? || @with_writer_temp

        rule if rule.arities.include?(arglist.children.size)
      end

      # Keep the original expressions outside the function: each runs once,
      # in order, in the caller's scope (including await and nonlocal exits).
      def compile_specialization(rule)
        helper :builtins
        push dce_use(meth)
        args = arglist.children.map.with_index { |arg, i| compiler.fragment("$arg#{i}", scope, arg) }
        params = ['$recv', *args.map(&:code)].join(', ')
        condition = "$method && $method === $builtins#{method_jsid}"
        condition += " && #{rule.guard}" if rule.guard

        push "((#{params}) => {"
        indent do
          line "const $method = $recv#{method_jsid};"
          line "if (#{condition}) {"
          indent { instance_exec(*args, &rule.body) }
          line '}'
          line 'return $method.call(', *forwarded(args), ');'
        end
        line '})('
        compile_receiver
        push ', ', expr(arglist) unless args.empty?
        push ')'
      end
    end
  end
end
