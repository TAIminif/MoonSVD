///|
/// Find the first view by its fully qualified dotted name.
/// Use find_all or find_view when a name has multiple alternate groups.
pub fn Device::find(self : Device, path : String) -> Register? {
  for reg in self.registers {
    if reg.path == path {
      return Some(reg)
    }
  }
  None
}

///|
/// Return all views sharing a fully qualified register name in source order.
pub fn Device::find_all(self : Device, path : String) -> Array[Register] {
  self.registers.filter(reg => reg.path == path)
}

///|
/// Select a named alternate group; None selects the ungrouped default view.
pub fn Device::find_view(
  self : Device,
  path : String,
  group : String?,
) -> Register? {
  for reg in self.registers {
    if reg.path == path && reg.alternate_group == group {
      return Some(reg)
    }
  }
  None
}

///|
/// Return every register at this start address, including alternate views.
pub fn Device::at(self : Device, address : UInt64) -> Array[Register] {
  self.registers.filter(reg => reg.address == address)
}

///|
fn decoded_field_value(field : Field, size : Int32, value : UInt64) -> UInt64? {
  if size < 1 || size > 64 {
    return None
  }
  let size = size.to_uint64()
  if field.bit_width == 0UL ||
    field.bit_offset >= size ||
    field.bit_width > size - field.bit_offset {
    return None
  }
  let shifted = value >> field.bit_offset.to_int()
  let mask = if field.bit_width == 64UL {
    uint_limit
  } else {
    (1UL << field.bit_width.to_int()) - 1UL
  }
  Some(shifted & mask)
}

///|
/// Interpret a register value as one of its named fields.
pub fn Register::decode_field(
  self : Register,
  field_name : String,
  value : UInt64,
) -> UInt64? {
  for field in self.fields {
    if field.name == field_name {
      return decoded_field_value(field, self.size, value)
    }
  }
  None
}

///|
/// Decode all declared fields in their resolved order in one pass.
/// Invalid field ranges produce None; valid zero values produce Some(0).
pub fn Register::decode_fields(
  self : Register,
  value : UInt64,
) -> Array[(String, UInt64?)] {
  self.fields.map(field => {
    (field.name, decoded_field_value(field, self.size, value))
  })
}
