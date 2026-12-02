///|
test "query chip registers by path and exact address with 64-bit field decoding" {
  let input =
    #|<device><name>D</name><size>64</size><peripherals><peripheral><name>RCC</name>
    #|<baseAddress>0x40000000</baseAddress><registers><register><name>CR</name>
    #|<addressOffset>0</addressOffset><fields>
    #|<field><name>FULL</name><lsb>0</lsb><msb>63</msb></field>
    #|<field><name>TOP</name><bitOffset>60</bitOffset><bitWidth>4</bitWidth></field>
    #|<field><name>OUT</name><bitOffset>64</bitOffset></field>
    #|</fields></register></registers></peripheral></peripherals></device>
  let device = @moonsvd.parse(input)
  let reg = device.find("RCC.CR").unwrap()
  assert_eq(device.at(0x40000000UL).length(), 1)
  assert_true(device.at(0x40000001UL).is_empty())
  assert_true(device.find("CR") is None)
  assert_eq(
    reg.decode_field("FULL", 0xF000000000000001UL),
    Some(0xF000000000000001UL),
  )
  assert_eq(reg.decode_field("TOP", 0xF000000000000001UL), Some(15UL))
  assert_true(reg.decode_field("OUT", 0UL) is None)
}

///|
fn value_register(
  fields : String,
  size : Int32,
) -> @moonsvd.Register raise @moonsvd.SvdError {
  @moonsvd.parse(
    "<device><name>D</name><size>\{size}</size><peripherals><peripheral>" +
    "<name>P</name><baseAddress>0</baseAddress><registers><register>" +
    "<name>R</name><addressOffset>0</addressOffset><fields>" +
    fields +
    "</fields></register></registers></peripheral></peripherals></device>",
  )
  .find("P.R")
  .unwrap()
}

///|
test "bulk field decoding preserves 64-bit values and distinguishes invalid ranges from zero" {
  let reg = value_register(
    "<field><name>FULL</name><bitRange>[63:0]</bitRange></field>" +
    "<field><name>TOP</name><bitOffset>60</bitOffset><bitWidth>4</bitWidth></field>" +
    "<field><name>LOW</name><bitOffset>0</bitOffset><bitWidth>4</bitWidth></field>" +
    "<field><name>OUT</name><bitOffset>64</bitOffset></field>" +
    "<field><name>EMPTY</name><bitOffset>0</bitOffset><bitWidth>0</bitWidth></field>",
    64,
  )
  assert_eq(reg.decode_fields(0xF000000000000001UL), [
    ("FULL", Some(0xF000000000000001UL)),
    ("TOP", Some(15UL)),
    ("LOW", Some(1UL)),
    ("OUT", None),
    ("EMPTY", None),
  ])
  assert_eq(reg.decode_fields(0UL), [
    ("FULL", Some(0UL)),
    ("TOP", Some(0UL)),
    ("LOW", Some(0UL)),
    ("OUT", None),
    ("EMPTY", None),
  ])
}

///|
test "bulk field decoding uses resolved array and inherited field geometry" {
  let input =
    #|<device><name>D</name><size>8</size><peripherals><peripheral>
    #|<name>P</name><baseAddress>0</baseAddress><registers>
    #|<register><name>BASE</name><addressOffset>0</addressOffset><fields>
    #|<field><name>F%s</name><dim>2</dim><dimIncrement>4</dimIncrement>
    #|<bitOffset>0</bitOffset><bitWidth>4</bitWidth></field>
    #|</fields></register><register derivedFrom="BASE"><name>COPY</name>
    #|<addressOffset>1</addressOffset></register>
    #|</registers></peripheral></peripherals></device>
  let reg = @moonsvd.parse(input).find("P.COPY").unwrap()
  assert_eq(reg.decode_fields(0xA5UL), [("F0", Some(5UL)), ("F1", Some(10UL))])
}

///|
test "bulk field decoding handles one-bit 63-bit and empty registers" {
  let one = value_register(
    "<field><name>B</name><bitOffset>0</bitOffset></field>", 1,
  )
  assert_eq(one.decode_fields(1UL), [("B", Some(1UL))])
  let wide = value_register(
    "<field><name>TOP</name><bitOffset>62</bitOffset></field>" +
    "<field><name>OUT</name><bitOffset>18446744073709551615</bitOffset></field>",
    63,
  )
  assert_eq(wide.decode_fields(0x4000000000000001UL), [
    ("TOP", Some(1UL)),
    ("OUT", None),
  ])
  assert_eq(value_register("", 8).decode_fields(255UL), [])
}
