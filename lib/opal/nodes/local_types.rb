# frozen_string_literal: true

module Opal
  module Nodes
    # Facts about individual reads, not variable names. An assignment can
    # change the representation of a local partway through a method.
    class LocalTypes
      def initialize(body, args = nil)
        @reads = {}.compare_by_identity
        locals = {}
        args&.children&.each do |arg|
          name, kind = *arg
          locals[name] = :array if arg.type == :fake_arg && kind == :rest
        end
        # A binding, inline JS or an unmodelled write can invalidate even
        # earlier reads (for example via a callback on a loop back edge).
        visit(body, locals)
        @reads.clear if @unsupported
      end

      def [](node)
        @reads[node]
      end

      private

      def visit(node, locals)
        return if @unsupported || !node

        case node.type
        when :int, :float
          :number
        when :sym
          :string
        when :str
          :string if StringNode.primitive?(node.children.first)
        when :array
          node.children.each { |child| visit(child, locals) }
          :array
        when :splat
          visit(node.children.first, locals)
          nil
        when :prepare_post_args
          nil
        when :extract_restarg
          locals[node.children.first] = :array
        when :extract_post_arg
          locals[node.children.first] = nil
        when :masgn
          @unsupported = true if @in_block
          lhs, rhs = *node
          type = visit(rhs, locals)
          # A nested target or a setter can run arbitrary code between reads.
          lhs.children.each do |target|
            @unsupported = true unless target.type == :lvasgn
            locals.delete(target.children.first)
          end
          type
        when :lvar
          @reads[node] = locals[node.children.first]
        when :lvasgn
          @unsupported = true if @in_block
          name, value = *node
          locals[name] = visit(value, locals)
        when :begin, :kwbegin
          result = nil
          node.children.each do |child|
            result = visit(child, locals)
            break if @unsupported
          end
          result
        when :if
          test, yes, no = *node
          visit(test, locals)
          other = locals.dup
          left = visit(yes, locals)
          right = visit(no, other)
          intersect!(locals, other)
          left if left == right
        when :while, :until
          visit_loop(node, locals)
        when :send
          visit_call(node, locals)
        when :iter
          visit_block(node)
        when :nil, :true, :false, :self, :ivar, :gvar, :cvar, :initialize_iter_arg
          nil
        else
          @unsupported = true
        end
      end

      # A block may escape or run more than once. Check for writes to
      # captured locals, without assuming any outer type inside the block.
      def visit_block(node)
        outer = @in_block
        @in_block = true
        @unsupported = true unless node.meta[:original_args].children.all? { |arg| arg.type == :arg }
        visit(node.children.last, {})
        @in_block = outer
        nil
      end

      def visit_call(node, locals)
        receiver, method, *args = *node
        # Special calls may skip arguments, expose locals through binding,
        # or change dispatch via refinements. Writers can reorder operands.
        operator = CallNode::OPERATORS.key?(method)
        if !operator && (CallNode::SPECIALS.key?(method) || method.to_s.end_with?('='))
          @unsupported = true
          return
        end

        left = visit(receiver, locals)
        right = nil
        args.each { |arg| right = visit(arg, locals) }
        return unless args.size == 1 && left == :number && right == :number

        :number if %i[+ - * /].include?(method)
      end

      # Only facts true on entry AND after every iteration hold at the
      # loop head. Each retry drops at least one fact and revisits all reads.
      def visit_loop(node, locals)
        test, body = *node
        loop do
          after = locals.dup
          visit(test, after)
          visit(body, after)
          break if @unsupported || !intersect!(locals, after)
        end
        visit(test, locals)
        nil
      end

      def intersect!(locals, other)
        locals.select! { |name, type| type == other[name] }
      end
    end
  end
end
