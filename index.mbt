///|
/// A reusable path and exact-address index over a device's register collection.
/// The lookup tables are fixed at construction; register records are shared.
pub struct RegisterIndex {
  priv by_path : Map[String, Register]
  priv by_address : Map[UInt64, Array[Register]]
}

///|
/// Build lookup tables once when an application will query a device repeatedly.
/// Rebuild the index after adding or removing registers from the device.
pub fn Device::index(self : Device) -> RegisterIndex {
  let by_path : Map[String, Register] = Map([])
  let by_address : Map[UInt64, Array[Register]] = Map([])
  for register in self.registers {
    // Preserve Device::find's first-match behavior for edited collections.
    if !by_path.contains(register.path) {
      by_path[register.path] = register
    }
    match by_address.get(register.address) {
      Some(registers) => registers.push(register)
      None => by_address[register.address] = [register]
    }
  }
  { by_path, by_address, }
}

///|
/// Find a register by its fully qualified path without scanning the device.
pub fn RegisterIndex::find(self : RegisterIndex, path : String) -> Register? {
  self.by_path.get(path)
}

///|
/// Return a separate result array containing every view at this start address.
pub fn RegisterIndex::at(
  self : RegisterIndex,
  address : UInt64,
) -> Array[Register] {
  match self.by_address.get(address) {
    Some(registers) => registers.copy()
    None => []
  }
}
