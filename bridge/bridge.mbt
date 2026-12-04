///|
fn reply(code : Int32, report : Json) -> String {
  let result : Json = { "code": Json(code), "report": report }
  result.stringify()
}

///|
fn error_reply(code : Int32, message : String) -> String {
  reply(code, { "error": Json::string(message) })
}

///|
fn parse_unsigned(raw : String) -> UInt64? {
  if raw.length() > 128 {
    return None
  }
  try @string.parse_uint64(raw[:]) catch {
    _ => None
  } noraise {
    value => Some(value)
  }
}

///|
fn decode_reply(device : @svd.Device, payload : String) -> String {
  if payload.length() > 32_768 {
    return error_reply(2, "decode arguments are too long")
  }
  let arguments = @json.parse(payload[:]) catch {
    _ => return error_reply(2, "decode expects a register path and value")
  }
  let (path, raw, selection) = match arguments {
    Array([String(path), String(raw)]) => (path, raw, None)
    Array([String(path), String(raw), String(group)]) =>
      (path, raw, Some(group))
    _ =>
      return error_reply(
        2, "decode expects a register path, value and optional group",
      )
  }
  let register = match select_register(device, path, selection) {
    Ok(register) => register
    Err(message) => return error_reply(1, message)
  }
  let value = match parse_unsigned(raw) {
    Some(value) => value
    None =>
      return error_reply(
        2, "expected an unsigned 64-bit register value (at most 128 characters)",
      )
  }
  if register.size < 64 && value >= 1UL << register.size {
    return error_reply(2, "value is wider than the register")
  }
  let decoded = register.decode_fields(value)
  let invalid = decoded
    .filter(item => item.1 is None)
    .map(item => Json::string(item.0))
  let report : Json = {
    "path": Json::string(register.path),
    "address": Json::string("0x" + register.address.to_string(radix=16)),
    "size": Json(register.size),
    "alternateGroup": match register.alternate_group {
      Some(group) => Json::string(group)
      None => Json::null()
    },
    "value": Json::string("0x" + value.to_string(radix=16)),
    "fields": Json::array(
      decoded.map(item => {
        let (name, value) = item
        let emitted = match value {
          Some(value) => Json::string("0x" + value.to_string(radix=16))
          None => Json::null()
        }
        { "name": Json::string(name), "value": emitted }
      }),
    ),
    "invalidFields": Json::array(invalid),
  }
  reply(if invalid.is_empty() { 0 } else { 1 }, report)
}

///|
#export_name("execute")
pub fn execute(command : String, input : String, other : String) -> String {
  run_command(command, input, other) catch {
    error => error_reply(2, error.message())
  }
}

///|
fn run_command(
  command : String,
  input : String,
  other : String,
) -> String raise @svd.SvdError {
  let device = @svd.parse(input)
  match command {
    "inspect" => reply(0, device.json())
    "lookup" =>
      match select_register(device, other, None) {
        Ok(register) => reply(0, register.json())
        Err(message) => error_reply(1, message)
      }
    "lookup-view" => lookup_view_reply(device, other)
    "decode" => decode_reply(device, other)
    "at" => {
      let address = match parse_unsigned(other) {
        Some(address) => address
        None =>
          return error_reply(
            2, "expected an unsigned 64-bit address (at most 128 characters)",
          )
      }
      let registers = device.at(address)
      let report : Json = {
        "device": Json::string(device.name),
        "address": Json::string("0x" + address.to_string(radix=16)),
        "registers": Json::array(registers.map(@svd.Register::json)),
      }
      reply(if registers.is_empty() { 1 } else { 0 }, report)
    }
    "check" => {
      let findings = device.lint()
      let report : Json = {
        "device": Json::string(device.name),
        "registers": Json(device.registers.length()),
        "findings": Json::array(findings.map(@svd.Diagnostic::json)),
      }
      reply(if findings.is_empty() { 0 } else { 1 }, report)
    }
    "diff" => {
      let next = @svd.parse(other)
      let changes = device.diff(next)
      let report : Json = {
        "before": Json::string(device.name),
        "after": Json::string(next.name),
        "changes": Json::array(changes.map(@svd.Change::json)),
      }
      reply(if changes.is_empty() { 0 } else { 1 }, report)
    }
    _ => error_reply(2, "unknown command '\{command}'")
  }
}

///|
fn select_register(
  device : @svd.Device,
  path : String,
  selection : String?,
) -> Result[@svd.Register, String] {
  if selection is Some(group) {
    let group = if group == "" { None } else { Some(group) }
    return match device.find_view(path, group) {
      Some(register) => Ok(register)
      None =>
        Err("register '\{path}' with selected alternateGroup was not found")
    }
  }
  let views = device.find_all(path)
  match views.length() {
    0 => Err("register '\{path}' was not found")
    1 => Ok(views[0])
    _ =>
      Err(
        "ambiguous register '\{path}'; use --group to select a view or at to list all views",
      )
  }
}

///|
fn lookup_view_reply(device : @svd.Device, payload : String) -> String {
  if payload.length() > 32_768 {
    return error_reply(2, "lookup arguments are too long")
  }
  let arguments = @json.parse(payload[:]) catch {
    _ => return error_reply(2, "lookup expects a register path and group")
  }
  let (path, group) = match arguments {
    Array([String(path), String(group)]) => (path, group)
    _ => return error_reply(2, "lookup expects a register path and group")
  }
  match select_register(device, path, Some(group)) {
    Ok(register) => reply(0, register.json())
    Err(message) => error_reply(1, message)
  }
}
