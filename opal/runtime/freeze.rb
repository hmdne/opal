# backtick_javascript: true
# use_strict: true
# opal_runtime_mode: true
# helpers: prop, raise, uid

module ::Opal
  # Support for #freeze
  # -------------------

  # Common #freeze runtime support
  def self.freeze(obj)
    %x{
      $prop(obj, "$$frozen", true);

      // set $$id
      if (!obj.hasOwnProperty('$$id')) { $prop(obj, '$$id', $uid()); }

      if (obj.hasOwnProperty('$$meta')) {
        // freeze $$meta if it has already been set
        obj.$$meta.$freeze();
      } else {
        // ensure $$meta can be set lazily, $$meta is frozen when set in runtime.js
        $prop(obj, '$$meta', null);
      }

      // $$comparable is used internally and set multiple times
      // defining it before sealing ensures it can be modified later on
      if (!obj.hasOwnProperty('$$comparable')) { $prop(obj, '$$comparable', null); }

      // seal the Object
      Object.seal(obj);

      return obj;
    }
  end

  # Keep instance variables as data properties. Installing a different getter
  # and setter on every object forces V8 to use dictionary properties.
  def self.freeze_props(obj)
    %x{
      var own_props = Object.keys(obj), own_props_length = own_props.length, i, prop, desc;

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
