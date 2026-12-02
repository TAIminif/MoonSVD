///|
fn main {
  let xml =
    #|<device><name>Demo</name><size>32</size><peripherals>
    #|<peripheral><name>TIMER</name><baseAddress>0x40000000</baseAddress>
    #|<registers><register><name>CTRL</name><addressOffset>0</addressOffset>
    #|<fields><field><name>ENABLE</name><bitOffset>0</bitOffset></field>
    #|<field><name>MODE</name><bitOffset>4</bitOffset><bitWidth>2</bitWidth></field>
    #|</fields></register></registers></peripheral></peripherals></device>
  let register = (try! @svd.parse(xml)).find("TIMER.CTRL").unwrap()
  for (name, value) in register.decode_fields(0x21UL) {
    match value {
      Some(value) => println("\{name}=0x\{value.to_string(radix=16)}")
      None => println("\{name}: invalid field range")
    }
  }
}
