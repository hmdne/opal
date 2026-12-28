# backtick_javascript: true
# use_strict: true
# opal_runtime_mode: true
# helpers: prop, raise, uid

module ::Opal
  # Support for #freeze
  # -------------------

  %x{
    // Keep rarely used state off the receiver. Inherited setters still work
    // after Object.freeze and only writes need a map entry.
    function metadata_slot() {
      var values = new WeakMap();
      return {
        get: function() { return values.get(this); },
        set: function(value) { values.set(this, value); }
      };
    }

    Object.defineProperty(Opal.BasicObject.$$prototype, '$$meta', metadata_slot());
    Object.defineProperty(Opal.BasicObject.$$prototype, '$$comparable', metadata_slot());

    // Class#allocate sets $$id first. Other runtime fields, symbols and
    // non-enumerable properties may need to stay writable after #freeze.
    function only_ivars(obj, keys) {
      if (keys[0] !== '$$id') return false;
      // V8 can enumerate string keys and symbols separately faster than
      // building the combined Reflect.ownKeys list for ordinary instances.
      if (keys.length !== Object.getOwnPropertyNames(obj).length ||
          Object.getOwnPropertySymbols(obj).length !== 0) return false;
      for (var i = 1; i < keys.length; i++) {
        if (keys[i][0] === '$') return false;
      }
      return true;
    }
  }

  # Freeze ordinary instances in one transition instead of changing each
  # instance variable's descriptor separately.
  def self.freeze_object(obj)
    %x{
      var keys = Object.keys(obj);
      if (only_ivars(obj, keys)) {
        var meta = obj.$$meta;
        if (meta) meta.$freeze();
        Object.defineProperty(obj, '$$frozen', { value: true });
        return Object.freeze(obj);
      }

      Opal.freeze_props(obj, keys);
      return Opal.freeze(obj);
    }
  end

  # Common #freeze runtime support
  def self.freeze(obj)
    %x{
      $prop(obj, "$$frozen", true);

      // set $$id
      if (!obj.hasOwnProperty('$$id')) { $prop(obj, '$$id', $uid()); }

      var meta = obj.$$meta;
      if (meta && meta.$$singleton_of === obj) meta.$freeze();

      // seal the Object
      Object.seal(obj);

      return obj;
    }
  end

  # Keep instance variables as data properties. Installing a different getter
  # and setter on every object forces V8 to use dictionary properties.
  def self.freeze_props(obj, keys = undefined)
    %x{
      var own_props = keys || Object.keys(obj), own_props_length = own_props.length, i, prop, desc;

      for (i = 0; i < own_props_length; i++) {
        prop = own_props[i];

        if (prop[0] === '$') continue;

        desc = Object.getOwnPropertyDescriptor(obj, prop);

        if (desc && desc.writable) {
          Object.defineProperty(obj, prop, { writable: false });
        }
      }
    }
  end

  # Keep the error construction out of the hot assignment path.
  %x{
    function raise_frozen_error(obj) {
      $raise(Opal.FrozenError, "can't modify frozen " + (obj.$class()) + ": " + (obj), new Map([["receiver", obj]]));
    }
  }

  # Return the optional RHS so compiled instance variable assignments can
  # raise FrozenError even when the variable hasn't been set before.
  def self.deny_frozen_access(obj, value)
    %x{
      if (obj.$$frozen) raise_frozen_error(obj);
      return value;
    }
  end
end

::Opal
