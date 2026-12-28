# backtick_javascript: true
# use_strict: true
# opal_runtime_mode: true
# helpers: truthy, deny_frozen_access

# rubocop:disable Layout/EmptyLineBetweenDefs

module ::Opal
  # Operator helpers
  # ----------------

  %x{
    function are_both_numbers(l,r) {
      return typeof(l) === 'number' && typeof(r) === 'number'
    }
  }

  def self.rb_plus(l, r) =
    `are_both_numbers(l,r) ? l + r : (typeof l === 'string' && typeof r === 'string') ? l + r : l['$+'](r)`
  def self.rb_minus(l, r) =
    `are_both_numbers(l,r) ? l - r : l['$-'](r)`
  def self.rb_times(l, r) =
    `are_both_numbers(l,r) ? l * r : l['$*'](r)`
  def self.rb_divide(l, r) =
    `are_both_numbers(l,r) ? l / r : l['$/'](r)`
  def self.rb_lt(l, r) =
    `are_both_numbers(l,r) ? l < r : l['$<'](r)`
  def self.rb_gt(l, r) =
    `are_both_numbers(l,r) ? l > r : l['$>'](r)`
  def self.rb_le(l, r) =
    `are_both_numbers(l,r) ? l <= r : l['$<='](r)`
  def self.rb_ge(l, r) =
    `are_both_numbers(l,r) ? l >= r : l['$>='](r)`

  # Optimized helpers for calls like $truthy((a)['$==='](b)) -> $eqeqeq(a, b)
  %x{
    // Leave objects and mixed types to Ruby, even when comparing an object to itself.
    function compare_primitives(lhs, rhs, if_equal) {
      if (typeof lhs === 'string' || typeof lhs === 'number') {
        if (lhs === rhs) return if_equal;
        if (typeof lhs === typeof rhs) return !if_equal;
      }
    }
  }

  def self.eqeq(lhs, rhs) =
    `compare_primitives(lhs, rhs, true) ?? $truthy(lhs['$=='](rhs))`
  def self.eqeqeq(lhs, rhs) =
    `compare_primitives(lhs, rhs, true) ?? $truthy(lhs['$==='](rhs))`
  def self.neqeq(lhs, rhs) =
    `compare_primitives(lhs, rhs, false) ?? $truthy(lhs['$!='](rhs))`

  def self.not(arg)
    %x{
      if (undefined === arg || null === arg || false === arg || nil === arg) return true;
      if (true === arg || arg['$!'].$$pristine) return false;
      return $truthy(arg['$!']());
    }
  end

  # Shortcuts - optimized function generators for simple kinds of functions

  def self.return_self = `this`

  def self.return_ivar(ivar)
    %x{
      return function() {
        return this[ivar] ?? nil;
      }
    }
  end

  def self.assign_ivar(ivar)
    %x{
      return function(val) {
        $deny_frozen_access(this);
        return this[ivar] = val;
      }
    }
  end

  def self.assign_ivar_val(ivar, static_val)
    %x{
      return function() {
        $deny_frozen_access(this);
        return this[ivar] = static_val;
      }
    }
  end

  # See TargetedPatches#pack_integers. Decode directly into the final array
  # without splitting the string or creating a string for each number.
  def self.unpack_ints(data, size)
    %x{
      const result = new Array(size);
      let pos = 0, last = 0, repeat = false;
      for (let i = 0; i < data.length; i++) {
        let digit = data.charCodeAt(i) - 63, token = digit & 31;
        for (let shift = 5; digit >= 32; shift += 5) {
          digit = data.charCodeAt(++i) - 63;
          token |= (digit & 31) << shift;
        }

        if (repeat) {
          const value = result[pos - 1];
          for (let j = 0; j < token; j++) result[pos++] = value;
          repeat = false;
        } else if (token === 0) {
          repeat = true;
        } else if (token === 1) {
          result[pos++] = nil;
        } else {
          token -= 2;
          last += (token >>> 1) ^ -(token & 1);
          result[pos++] = last;
        }
      }
      return result;
    }
  end

  # Mixed literals and arrays that are shorter as comma-separated text.
  def self.large_array_unpack(str)
    %x{
      var array = str.split(","), length = array.length, i;
      for (i = 0; i < length; i++) {
        switch(array[i][0]) {
          case undefined:
            array[i] = nil
            break;
          case '-':
          case '0':
          case '1':
          case '2':
          case '3':
          case '4':
          case '5':
          case '6':
          case '7':
          case '8':
          case '9':
            array[i] = +array[i];
        }
      }
      return array;
    }
  end
end

::Opal

# rubocop:enable Layout/EmptyLineBetweenDefs
