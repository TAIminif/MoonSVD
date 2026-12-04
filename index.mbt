///|
/// A reusable path and exact-address index over a device's register collection.
/// The lookup tables are fixed at construction; register records are shared.
pub struct RegisterIndex {
  priv by_path : Map[String, Array[Register]]
  priv by_address : Map[UInt64, Array[Register]]
}

///|
/// Build lookup tables once when an application will query a device repeatedly.
/// Rebuild the index after adding or removing registers from the device.
pub fn Device::index(self : Device) -> RegisterIndex {
  let by_path : Map[String, Array[Register]] = Map([])
  let by_address : Map[UInt64, Array[Register]] = Map([])
  for register in self.registers {
    match by_path.get(register.path) {
      Some(registers) => registers.push(register)
      None => by_path[register.path] = [register]
    }
    match by_address.get(register.address) {
      Some(registers) => registers.push(register)
      None => by_address[register.address] = [register]
    }
  }
  { by_path, by_address, }
}

///|
/// Find the first view by its fully qualified path without scanning the device.
pub fn RegisterIndex::find(self : RegisterIndex, path : String) -> Register? {
  self.by_path.get(path).bind(registers => registers.get(0))
}

///|
/// Return a separate result array containing all views of this register name.
pub fn RegisterIndex::find_all(
  self : RegisterIndex,
  path : String,
) -> Array[Register] {
  match self.by_path.get(path) {
    Some(registers) => registers.copy()
    None => []
  }
}

///|
/// Select a named alternate group; None selects the ungrouped default view.
pub fn RegisterIndex::find_view(
  self : RegisterIndex,
  path : String,
  group : String?,
) -> Register? {
  if self.by_path.get(path) is Some(registers) {
    for reg in registers {
      if reg.alternate_group == group {
        return Some(reg)
      }
    }
  }
  None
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
