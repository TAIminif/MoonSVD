///|
fn main {
  let xml =
    #|<device><name>Views</name><size>32</size><peripherals>
    #|<peripheral><name>UART</name><baseAddress>0x40000000</baseAddress><registers>
    #|<register><name>DATA</name><alternateGroup>DATA_MODE</alternateGroup><addressOffset>0</addressOffset>
    #|<fields><field><name>VALUE</name><bitOffset>0</bitOffset><bitWidth>8</bitWidth></field></fields></register>
    #|<register><name>DATA</name><alternateGroup>CONTROL_MODE</alternateGroup><addressOffset>0</addressOffset>
    #|<fields><field><name>VALUE</name><bitOffset>8</bitOffset><bitWidth>4</bitWidth></field></fields></register>
    #|</registers></peripheral></peripherals></device>
  let device = try! @svd.parse(xml)
  let index = device.index()
  for reg in index.at(0x40000000UL) {
    println("\{reg.path} [\{reg.alternate_group.unwrap()}]")
  }
  let control = index.find_view("UART.DATA", Some("CONTROL_MODE")).unwrap()
  let value = control.decode_field("VALUE", 0xa05UL).unwrap()
  println("CONTROL_MODE.VALUE=\{value}")
}
