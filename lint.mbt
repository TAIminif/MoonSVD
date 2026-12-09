///|
/// A semantic diagnostic for a resolved device.
pub struct Diagnostic {
  code : String
  path : String
  line : Int32
  message : String
}

///|
fn finding(
  code : String,
  path : String,
  line : Int32,
  message : String,
) -> Diagnostic {
  { code, path, line, message, }
}

///|
fn access_modes(access : String?) -> (Bool, Bool) {
  match access {
    Some("read-only") => (true, false)
    Some("write-only") | Some("writeOnce") => (false, true)
    _ => (true, true)
  }
}

///|
fn bit_mask(width : Int32) -> UInt64 {
  if width == 64 {
    uint_limit
  } else {
    (1UL << width) - 1UL
  }
}

///|
fn check_write_range(
  constraint : WriteConstraint?,
  mask : UInt64,
  path : String,
  line : Int32,
  output : Array[Diagnostic],
) -> Unit {
  if constraint is Some(Range(_, maximum)) && maximum > mask {
    output.push(
      finding(
        "write-constraint-width", path, line, "write constraint range is wider than the target",
      ),
    )
  }
}

///|
fn bit_checks(reg : Register, output : Array[Diagnostic]) -> Unit {
  let mask = bit_mask(reg.size)
  if reg.reset_value is Some(value) && value > mask {
    output.push(
      finding(
        "reset-width",
        reg.path,
        reg.line,
        "reset value is wider than the register",
      ),
    )
  }
  if reg.reset_mask is Some(value) && value > mask {
    output.push(
      finding(
        "reset-mask-width",
        reg.path,
        reg.line,
        "reset mask is wider than the register",
      ),
    )
  }
  check_write_range(
    reg.behavior.write_constraint,
    mask,
    reg.path,
    reg.line,
    output,
  )
  let readers : Array[Field?] = Array::make(reg.size, None)
  let writers : Array[Field?] = Array::make(reg.size, None)
  for field in reg.fields {
    let path = "\{reg.path}.\{field.name}"
    let width = reg.size.to_uint64()
    if field.bit_width == 0UL ||
      field.bit_offset >= width ||
      field.bit_width > width - field.bit_offset {
      output.push(
        finding(
          "field-range",
          path,
          field.line,
          "field does not fit in the register",
        ),
      )
      continue
    }
    check_write_range(
      field.behavior.write_constraint,
      bit_mask(field.bit_width.to_int()),
      path,
      field.line,
      output,
    )
    let (can_read, can_write) = access_modes(field.access)
    let mut collision : Field? = None
    for
      bit in field.bit_offset.to_int()..<(field.bit_offset + field.bit_width).to_int() {
      if can_read {
        match readers[bit] {
          Some(previous) => collision = Some(previous)
          None => readers[bit] = Some(field)
        }
      }
      if can_write {
        match writers[bit] {
          Some(previous) => collision = Some(previous)
          None => writers[bit] = Some(field)
        }
      }
    }
    if collision is Some(previous) {
      output.push(
        finding(
          "field-overlap",
          path,
          field.line,
          "field overlaps '\{previous.name}'",
        ),
      )
    }
  }
}

///|
fn register_width(reg : Register) -> UInt64 {
  ((reg.size + 7) / 8).to_uint64()
}

///|
fn alias_path(reg : Register, target : String) -> String {
  if target.contains(".") {
    target
  } else {
    "\{reg.parent}.\{target}"
  }
}

///|
fn alias_representative(parents : Map[String, String], path : String) -> String {
  let mut root = path
  while parents.get(root) is Some(next) {
    root = next
  }
  let mut current = path
  while parents.get(current) is Some(next) {
    parents[current] = root
    current = next
  }
  root
}

///|
fn resolve_aliases(
  registers : Array[Register],
  by_path : Map[String, Array[Register]],
) -> Map[String, String?] {
  let roots : Map[String, String?] = Map([])
  let active : Map[String, Bool] = Map([])
  for reg in registers {
    if roots.contains(view_identity(reg.path, reg.alternate_group)) {
      continue
    }
    let chain : Array[String] = []
    let mut current = reg
    let mut root : String? = None
    for ;; {
      if roots.get(view_identity(current.path, current.alternate_group))
        is Some(cached) {
        root = cached
        break
      }
      if active.contains(view_identity(current.path, current.alternate_group)) {
        break
      }
      active[view_identity(current.path, current.alternate_group)] = true
      chain.push(view_identity(current.path, current.alternate_group))
      match current.alternate_register {
        None => {
          root = Some(view_identity(current.path, current.alternate_group))
          break
        }
        Some(target) =>
          match alias_target(current, alias_path(current, target), by_path) {
            Some(peer) if peer.address == current.address &&
              register_width(peer) == register_width(current) => current = peer
            _ => break
          }
      }
    }
    // Cache invalid chains as well, including every dependent of a cycle.
    for path in chain {
      roots[path] = root
      active.remove(path)
    }
  }
  let groups : Map[(String, String, UInt64, UInt64), String] = Map([])
  let parents : Map[String, String] = Map([])
  for reg in registers {
    if reg.alternate_group is Some(group) && group != "" {
      match roots.get(view_identity(reg.path, reg.alternate_group)) {
        Some(Some(root)) => {
          let key = (reg.parent, group, reg.address, register_width(reg))
          match groups.get(key) {
            None => groups[key] = root
            Some(previous) => {
              let previous_root = alias_representative(parents, previous)
              let current_root = alias_representative(parents, root)
              if previous_root != current_root {
                parents[current_root] = previous_root
              }
            }
          }
        }
        _ => ()
      }
    }
  }
  let families : Map[(String, UInt64, UInt64), String] = Map([])
  for reg in registers {
    if roots.get(view_identity(reg.path, reg.alternate_group))
      is Some(Some(root)) {
      let key = (reg.path, reg.address, register_width(reg))
      match families.get(key) {
        None => families[key] = root
        Some(previous) => {
          let previous_root = alias_representative(parents, previous)
          let current_root = alias_representative(parents, root)
          if previous_root != current_root {
            parents[current_root] = previous_root
          }
        }
      }
    }
  }
  for reg in registers {
    if roots.get(view_identity(reg.path, reg.alternate_group))
      is Some(Some(root)) {
      roots[view_identity(reg.path, reg.alternate_group)] = Some(
        alias_representative(parents, root),
      )
    }
  }
  roots
}

///|
fn is_register_alias(
  a : Register,
  b : Register,
  roots : Map[String, String?],
) -> Bool {
  let (a_read, a_write) = access_modes(a.access)
  let (b_read, b_write) = access_modes(b.access)
  let same_target = match roots.get(view_identity(a.path, a.alternate_group)) {
    Some(Some(root)) =>
      roots.get(view_identity(b.path, b.alternate_group)) == Some(Some(root))
    _ => false
  }
  if a.path == b.path &&
    a.address == b.address &&
    a.alternate_group != b.alternate_group {
    return true
  }
  a.address == b.address &&
  register_width(a) == register_width(b) &&
  (
    (!(a_read && b_read) && !(a_write && b_write)) ||
    (
      a.alternate_group is Some(left) &&
      left != "" &&
      b.alternate_group == Some(left) &&
      a.parent == b.parent
    ) ||
    same_target
  )
}

///|
fn check_alternate_group_addresses(
  by_path : Map[String, Array[Register]],
  output : Array[Diagnostic],
) -> Unit {
  for _, views in by_path {
    if views.length() < 2 {
      continue
    }
    // Prefer the ungrouped view as the reference when one is present.
    let mut reference = views[0]
    for view in views {
      if view.alternate_group is None {
        reference = view
        break
      }
    }
    for view in views {
      if view.alternate_group != reference.alternate_group &&
        view.address != reference.address {
        let group = view.alternate_group.unwrap_or("<default>")
        let address = view.address.to_string(radix=16)
        let expected = reference.address.to_string(radix=16)
        output.push(
          finding(
            "alternate-group-address",
            view.path,
            view.line,
            "alternateGroup '\{group}' starts at 0x\{address}; expected the shared address 0x\{expected}",
          ),
        )
      }
    }
  }
}

///|
/// Inspect field bounds, reset values, alternate views and address collisions.
/// Distinct peripherals are checked independently because vendor SVDs can expose alternate views.
pub fn Device::lint(self : Device) -> Array[Diagnostic] {
  let output = []
  let by_path : Map[String, Array[Register]] = Map([])
  let by_peripheral : Map[String, Array[Register]] = Map([])
  for reg in self.registers {
    bit_checks(reg, output)
    match by_path.get(reg.path) {
      Some(views) => views.push(reg)
      None => by_path[reg.path] = [reg]
    }
    let peripheral = reg.path.split(".").next().unwrap().to_owned()
    match by_peripheral.get(peripheral) {
      Some(group) => group.push(reg)
      None => by_peripheral[peripheral] = [reg]
    }
  }
  check_alternate_group_addresses(by_path, output)
  let roots = resolve_aliases(self.registers, by_path)
  let cluster_roots = resolve_cluster_aliases(self.clusters, output)
  for reg in self.registers {
    if reg.alternate_register is Some(target) {
      let path = alias_path(reg, target)
      match roots.get(view_identity(reg.path, reg.alternate_group)) {
        Some(Some(_)) => ()
        _ =>
          output.push(
            finding(
              "alternate-register",
              reg.path,
              reg.line,
              "invalid alternate register '\{path}'",
            ),
          )
      }
    }
  }
  for _, registers in by_peripheral {
    registers.sort_by((a, b) => {
      if a.address == b.address {
        a.path.lexical_compare(b.path)
      } else {
        a.address.compare(b.address)
      }
    })
    let mut active : Array[(UInt64, Register)] = []
    for reg in registers {
      let extent = register_width(reg) - 1UL
      if reg.address > uint_limit - extent {
        output.push(
          finding(
            "register-range",
            reg.path,
            reg.line,
            "register extends beyond the address space",
          ),
        )
        continue
      }
      let end = reg.address + extent
      active = active.filter(item => item.0 >= reg.address)
      for (_, previous) in active {
        if !is_register_alias(previous, reg, roots) &&
          !shares_cluster_view(
            previous.parent,
            reg.parent,
            self.clusters,
            cluster_roots,
          ) {
          output.push(
            finding(
              "register-overlap",
              reg.path,
              reg.line,
              "address range overlaps '\{previous.path}'",
            ),
          )
          break
        }
      }
      if active.length() == 128 {
        output.push(
          finding(
            "overlap-density",
            reg.path,
            reg.line,
            "more than 128 overlapping registers at this address",
          ),
        )
      } else {
        active.push((end, reg))
      }
    }
  }
  output.sort_by((a, b) => {
    if a.path == b.path {
      a.code.lexical_compare(b.code)
    } else {
      a.path.lexical_compare(b.path)
    }
  })
  output
}

///|
fn alias_target(
  reg : Register,
  path : String,
  by_path : Map[String, Array[Register]],
) -> Register? {
  let candidates = match by_path.get(path) {
    None => return None
    Some(views) => views
  }
  if candidates.length() == 1 {
    return Some(candidates[0])
  }
  let peers = candidates.filter(peer => {
    view_identity(peer.path, peer.alternate_group) !=
    view_identity(reg.path, reg.alternate_group)
  })
  if peers.length() == 1 {
    return Some(peers[0])
  }
  let matching = peers.filter(peer => {
    peer.alternate_group == reg.alternate_group
  })
  if matching.length() == 1 {
    Some(matching[0])
  } else {
    None
  }
}
