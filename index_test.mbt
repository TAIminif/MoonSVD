///|
fn indexed_device(
  base : String,
  registers : String,
) -> @moonsvd.Device raise @moonsvd.SvdError {
  @moonsvd.parse(
    "<device><name>D</name><size>8</size><peripherals><peripheral>" +
    "<name>P</name><baseAddress>\{base}</baseAddress><registers>" +
    registers +
    "</registers></peripheral></peripherals></device>",
  )
}

///|
test "register index keeps full UInt64 addresses and all expanded alias views" {
  let device = indexed_device(
    "18446744073709551614",
    "<register><name>R%s</name><dim>2</dim><dimIncrement>1</dimIncrement>" +
    "<addressOffset>0</addressOffset><alternateGroup>VIEW</alternateGroup></register>" +
    "<register derivedFrom=\"R%s\"><name>COPY%s</name><addressOffset>0</addressOffset>" +
    "<alternateGroup>VIEW</alternateGroup></register>",
  )
  let index = device.index()
  assert_eq(index.find("P.R0").unwrap().address, 18446744073709551614UL)
  assert_eq(index.find("P.COPY1").unwrap().address, 18446744073709551615UL)
  assert_eq(index.at(18446744073709551615UL).map(reg => reg.path), [
    "P.R1", "P.COPY1",
  ])
  assert_eq(index.at(18446744073709551614UL).map(reg => reg.path), [
    "P.R0", "P.COPY0",
  ])
  assert_true(index.find("R0") is None)
  assert_true(index.find("P.MISSING") is None)
  assert_true(index.at(0UL).is_empty())
}

///|
test "register index isolates result arrays and fixes the indexed collection" {
  let register = "<register><name>R</name><addressOffset>0</addressOffset></register>"
  let device = indexed_device("0", register)
  let index = device.index()
  let returned = index.at(0UL)
  returned.clear()
  assert_eq(index.at(0UL).length(), 1)
  let replacement = indexed_device("8", register).registers[0]
  device.registers.clear()
  device.registers.push(replacement)
  assert_eq(index.find("P.R").unwrap().address, 0UL)
  assert_eq(device.find("P.R").unwrap().address, 8UL)
  assert_true(index.at(8UL).is_empty())
  assert_eq(device.index().at(8UL).length(), 1)
}

///|
test "register index agrees with first-path lookup and accepts an empty collection" {
  let register = "<register><name>R</name><addressOffset>0</addressOffset></register>"
  let device = indexed_device("0", register)
  device.registers.push(indexed_device("8", register).registers[0])
  let index = device.index()
  assert_eq(index.find("P.R").unwrap().address, 0UL)
  assert_eq(index.at(8UL).map(reg => reg.path), ["P.R"])
  let empty = indexed_device("0", "").index()
  assert_true(empty.find("P.R") is None)
  assert_true(empty.at(0UL).is_empty())
}
