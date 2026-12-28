# backtick_javascript: true
# use_strict: true
# opal_runtime_mode: true
# helpers: raise

module ::Opal
  %x{
    function splatArray(value) {
      if (value.$$is_array) return value;
      if (!value['$respond_to?']('to_a', true)) return null;

      var ary = value.$to_a();
      if (ary === nil) return null;
      if (!ary.$$is_array) {
        $raise(Opal.TypeError, "Can't convert " + value.$$class +
          " to Array (" + value.$$class + "#to_a gives " + ary.$$class + ")");
      }
      return ary;
    }
  }

  # Helpers for implementing multiple assignment
  # Our code for extracting the values and assigning them only works if the
  # return value is a JS array.
  # So if we get an Array subclass, extract the wrapped JS array from it

  # Used for: a, b = something (no splat)
  def self.to_ary(value)
    %x{
      if (value.$$is_array) {
        return value;
      }
      else if (value['$respond_to?']('to_ary', true)) {
        var ary = value.$to_ary();
        if (ary === nil) {
          return [value];
        }
        else if (ary.$$is_array) {
          return ary;
        }
        else {
          $raise(Opal.TypeError, "Can't convert " + value.$$class +
            " to Array (" + value.$$class + "#to_ary gives " + ary.$$class + ")");
        }
      }
      else {
        return [value];
      }
    }
  end

  # Read-only view for local destructuring with a single splat.
  def self.splat(value)
    `splatArray(value) || [value]`
  end

  # A leading splat supplies the new array for [*value] and (a, b = *value).
  # Even a custom to_a may return a shared or frozen array.
  def self.to_a(value)
    %x{
      var array = splatArray(value);
      if (array === null) return [value];

      var length = array.length, result = new Array(length), i;
      for (i = 0; i < length; i++) {
        result[i] = array[i];
      }
      return result;
    }
  end

  # For [a, *b], copy b into the fresh prefix before evaluating later elements.
  def self.append_splat(result, value)
    %x{
      var array = splatArray(value);
      if (array === null) {
        result.push(value);
      } else {
        var offset = result.length, length = array.length;
        // An indexed write past the last array index would silently add a property.
        if (offset + length > 0xffffffff) throw new RangeError("Invalid array length");
        for (var i = 0; i < length; i++) {
          result[offset + i] = array[i];
        }
      }
      return result;
    }
  end
end

::Opal
