# frozen_string_literal: true

require 'opal/nodes/base'

module Opal
  module Nodes
    class ArrayNode < Base
      handle :array

      def compile
        start = 0
        children.each_with_index do |child, index|
          next unless child.type == :splat

          compile_group(start, index) if start < index
          if index.zero?
            push expr(child)
          else
            # The prefix is always a fresh array, even for [*a, *b].
            helper :append_splat
            unshift '$append_splat('
            push ', ', recv(child.children.first), ')'
          end
          start = index + 1
        end
        compile_group(start, children.size) if start.zero? || start < children.size
      end

      private

      def compile_group(start, stop)
        push(start.zero? ? '[' : '.concat([')
        compile_elements(children[start...stop])
        push(start.zero? ? ']' : '])')
      end

      def compile_elements(elements)
        elements.each_with_index do |element, index|
          push ', ' unless index.zero?
          push expr(element)
        end
      end
    end
  end
end
