# frozen_string_literal: true

require 'opal/nodes/array'

module Opal
  module Nodes
    class ArglistNode < ArrayNode
      handle :arglist

      def compile
        if children.any? { |child| child.type == :splat }
          super
        else
          compile_elements(children)
        end
      end
    end
  end
end
