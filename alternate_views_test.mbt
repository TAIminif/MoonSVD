///|
fn view_device(registers : String, extra~ : String = "") -> String {
  "<device><name>Views</name><size>32</size><peripherals>" +
  "<peripheral><name>P</name><baseAddress>0x40000000</baseAddress><registers>" +
  registers +
  "</registers></peripheral>" +
  extra +
  "</peripherals></device>"
}

///|
fn view_register(group : String, width~ : String = "32") -> String {
  "<register><name>R</name><alternateGroup>" +
  group +
  "</alternateGroup><addressOffset>0</addressOffset><size>" +
  width +
  "</size><fields><field><name>VALUE</name><bitOffset>0</bitOffset>" +
  "<bitWidth>4</bitWidth></field></fields></register>"
}

///|
test "same-name same-address alternate groups retain both register views" {
  let device = @moonsvd.parse(
    view_device(view_register("READ") + view_register("WRITE")),
  )
  assert_eq(device.registers.length(), 2)
  assert_eq(device.at(0x40000000UL).map(reg => reg.alternate_group), [
    Some("READ"),
    Some("WRITE"),
  ])
  assert_true(device.lint().is_empty())
}

///|
test "view lookup and indexes retain names groups and separate result arrays" {
  let device = @moonsvd.parse(
    view_device(view_register("READ") + view_register("WRITE")),
  )
  let index = device.index()
  assert_eq(device.find("P.R").unwrap().alternate_group, Some("READ"))
  assert_eq(index.find("P.R").unwrap().alternate_group, Some("READ"))
  for group in ["READ", "WRITE"] {
    let reg = device.find_view("P.R", Some(group)).unwrap()
    assert_eq(reg.name, "R")
    assert_eq(reg.path, "P.R")
    assert_eq(reg.fields[0].name, "VALUE")
    assert_eq(
      index.find_view("P.R", Some(group)).unwrap().alternate_group,
      Some(group),
    )
  }
  assert_true(device.find_view("P.R", None) is None)
  assert_true(index.find_view("P.R", Some("MISSING")) is None)
  assert_true(device.find_all("MISSING").is_empty())
  assert_true(index.find_all("MISSING").is_empty())
  let returned = index.find_all("P.R")
  returned.clear()
  let direct = device.find_all("P.R")
  direct.clear()
  assert_eq(index.find_all("P.R").length(), 2)
  assert_eq(device.registers.length(), 2)
  assert_eq(index.at(0x40000000UL).length(), 2)
}

///|
test "ungrouped default view coexists with a grouped view of different width" {
  let plain = view_register("DEFAULT").replace_all(
    old="<alternateGroup>DEFAULT</alternateGroup>",
    new="",
  )
  let device = @moonsvd.parse(
    view_device(plain + view_register("NARROW", width="8")),
  )
  assert_eq(device.find_view("P.R", None).unwrap().size, 32)
  assert_eq(device.index().find_view("P.R", None).unwrap().size, 32)
  assert_eq(device.find_view("P.R", Some("NARROW")).unwrap().size, 8)
  assert_eq(device.at(0x40000000UL).length(), 2)
  assert_true(device.lint().is_empty())
}

///|
test "duplicate view identities and empty groups remain invalid" {
  for
    body in [
      view_register("READ") + view_register("READ"),
      view_register("READ").replace_all(
        old="<alternateGroup>READ</alternateGroup>",
        new="",
      ) +
      view_register("READ").replace_all(
        old="<alternateGroup>READ</alternateGroup>",
        new="",
      ),
      view_register(""),
      view_register("READ") +
      "<cluster><name>R</name><addressOffset>0</addressOffset></cluster>",
    ] {
    try @moonsvd.parse(view_device(body)) catch {
      @moonsvd.Invalid(_, _, _) => ()
    } noraise {
      _ => fail("invalid duplicate identity was accepted")
    }
  }
}

///|
test "same field names in alternate views keep distinct geometry and decode values" {
  let high = view_register("HIGH").replace_all(
    old="<bitOffset>0</bitOffset>",
    new="<bitOffset>8</bitOffset>",
  )
  let device = @moonsvd.parse(view_device(view_register("LOW") + high))
  assert_eq(
    device.find_view("P.R", Some("LOW")).unwrap().decode_field("VALUE", 0xa05UL),
    Some(5UL),
  )
  assert_eq(
    device
    .find_view("P.R", Some("HIGH"))
    .unwrap()
    .decode_field("VALUE", 0xa05UL),
    Some(10UL),
  )
  assert_true(device.lint().is_empty())
}

///|
test "alternate views expand arrays inside nested clusters and derived peripherals" {
  let views = (view_register("READ") + view_register("WRITE")).replace_all(
    old="<name>R</name>",
    new="<dim>2</dim><dimIncrement>4</dimIncrement><name>R%s</name>",
  )
  let body = "<cluster><dim>2</dim><dimIncrement>16</dimIncrement><name>C%s</name><addressOffset>0</addressOffset><cluster><name>N</name><addressOffset>0</addressOffset>" +
    views +
    "</cluster></cluster>"
  let extra = "<peripheral derivedFrom=\"P\"><name>Q</name><baseAddress>0x50000000</baseAddress></peripheral>"
  let device = @moonsvd.parse(view_device(body, extra~))
  assert_eq(device.registers.length(), 16)
  assert_eq(device.find_all("P.C1.N.R1").length(), 2)
  assert_eq(device.index().at(0x50000014UL).length(), 2)
  assert_eq(
    device.find_view("Q.C1.N.R1", Some("WRITE")).unwrap().address,
    0x50000014UL,
  )
  assert_true(device.lint().is_empty())
}

///|
test "derived peripheral override replaces only the matching alternate group" {
  let replacement = view_register("WRITE", width="16")
  let extra = "<peripheral derivedFrom=\"P\"><name>Q</name><baseAddress>0x50000000</baseAddress><registers>" +
    replacement +
    "</registers></peripheral>" +
    "<peripheral derivedFrom=\"Q\"><name>S</name><baseAddress>0x60000000</baseAddress></peripheral>"
  let device = @moonsvd.parse(
    view_device(view_register("READ") + view_register("WRITE"), extra~),
  )
  assert_eq(device.registers.length(), 6)
  for owner in ["Q", "S"] {
    assert_eq(device.find_view(owner + ".R", Some("READ")).unwrap().size, 32)
    assert_eq(device.find_view(owner + ".R", Some("WRITE")).unwrap().size, 16)
  }
  assert_true(device.lint().is_empty())
}

///|
test "same-name derived register can inherit the other view without a cycle" {
  for reverse in [false, true] {
    let base = view_register("READ")
    let derived = "<register derivedFrom=\"R\"><name>R</name><description>Write view</description><alternateGroup>WRITE</alternateGroup><addressOffset>0</addressOffset></register>"
    let body = if reverse { derived + base } else { base + derived }
    let device = @moonsvd.parse(view_device(body))
    assert_eq(device.find_all("P.R").length(), 2)
    assert_eq(
      device.find_view("P.R", Some("WRITE")).unwrap().fields[0].bit_width,
      4UL,
    )
    assert_true(device.lint().is_empty())
  }
}

///|
test "inherited alternateGroup participates in duplicate detection and selection" {
  let seed = view_register("READ")
    .replace_all(old="<name>R</name>", new="<name>BASE</name>")
    .replace_all(
      old="<addressOffset>0</addressOffset>",
      new="<addressOffset>4</addressOffset>",
    )
  let derived = "<register derivedFrom=\"BASE\"><name>R</name><addressOffset>0</addressOffset></register>"
  let device = @moonsvd.parse(
    view_device(seed + derived + view_register("WRITE")),
  )
  assert_eq(device.find_view("P.R", Some("READ")).unwrap().fields.length(), 1)
  try
    @moonsvd.parse(view_device(seed + derived + view_register("READ")))
  catch {
    @moonsvd.Invalid(_, _, _) => ()
  } noraise {
    _ => fail("inherited duplicate group was accepted")
  }
}

///|
test "qualified field inheritance stays in its own grouped register view" {
  let low = view_register("LOW")
  let high = view_register("HIGH").replace_all(
    old="<bitOffset>0</bitOffset>",
    new="<bitOffset>8</bitOffset>",
  )
  let fields = "<field derivedFrom=\"P.R.VALUE\"><name>COPY</name><bitOffset>16</bitOffset></field>"
  let body = (low + high).replace_all(old="</fields>", new=fields + "</fields>")
  let device = @moonsvd.parse(view_device(body))
  for group in ["LOW", "HIGH"] {
    let reg = device.find_view("P.R", Some(group)).unwrap()
    assert_eq(reg.fields[1].name, "COPY")
    assert_eq(reg.fields[1].bit_width, 4UL)
    assert_eq(reg.fields[1].bit_offset, 16UL)
  }
}

///|
test "ambiguous register inheritance is rejected rather than choosing a view" {
  let body = view_register("READ") +
    view_register("WRITE") +
    "<register derivedFrom=\"R\"><name>COPY</name><addressOffset>4</addressOffset></register>"
  try @moonsvd.parse(view_device(body)) catch {
    @moonsvd.Invalid(_, _, detail) =>
      assert_true(detail.contains("ambiguous derivedFrom"))
  } noraise {
    _ => fail("ambiguous view reference was silently selected")
  }
}

///|
test "diff preserves every grouped view independent of declaration order" {
  let left = @moonsvd.parse(
    view_device(view_register("READ") + view_register("WRITE")),
  )
  let reordered = @moonsvd.parse(
    view_device(view_register("WRITE") + view_register("READ")),
  )
  assert_true(left.diff(reordered).is_empty())
  let changed = @moonsvd.parse(
    view_device(view_register("WRITE", width="16") + view_register("READ")),
  )
  let changes = left.diff(changed)
  assert_eq(changes.length(), 1)
  assert_eq(changes[0].path, "P.R")
  assert_eq(changes[0].after.unwrap().alternate_group, Some("WRITE"))
  assert_eq(changes[0].properties, ["size"])
  let removed = left.diff(@moonsvd.parse(view_device(view_register("READ"))))
  assert_eq(removed.length(), 1)
  assert_eq(removed[0].before.unwrap().alternate_group, Some("WRITE"))
  assert_eq(removed[0].properties, ["removed"])
  let added = @moonsvd.parse(view_device(view_register("READ"))).diff(left)
  assert_eq(added.length(), 1)
  assert_eq(added[0].after.unwrap().alternate_group, Some("WRITE"))
  assert_eq(added[0].properties, ["added"])
}

///|
test "group names with dots cannot collide with field identities" {
  let device = @moonsvd.parse(
    view_device(view_register("READ") + view_register("READ.VALUE")),
  )
  assert_eq(device.find_all("P.R").length(), 2)
  assert_eq(
    device.find_view("P.R", Some("READ.VALUE")).unwrap().fields[0].name,
    "VALUE",
  )
  assert_true(device.lint().is_empty())
}

///|
test "alternate aliases resolve grouped targets and still flag ambiguous targets" {
  let views = view_register("READ") + view_register("WRITE")
  let alias_xml = "<register><name>A</name><alternateGroup>READ</alternateGroup><alternateRegister>R</alternateRegister><addressOffset>0</addressOffset></register>"
  let device = @moonsvd.parse(view_device(views + alias_xml))
  assert_true(device.lint().is_empty())
  let ambiguous = alias_xml.replace_all(
    old="<alternateGroup>READ</alternateGroup>",
    new="",
  )
  let findings = @moonsvd.parse(view_device(views + ambiguous)).lint()
  assert_eq(
    findings.filter(item => item.code == "alternate-register").length(),
    1,
  )
}

///|
test "alternate views do not hide unrelated address overlaps" {
  let unrelated = "<register><name>OTHER</name><addressOffset>0</addressOffset></register>"
  let findings = @moonsvd.parse(
    view_device(view_register("READ") + view_register("WRITE") + unrelated),
  ).lint()
  assert_eq(
    findings.filter(item => item.code == "register-overlap").length(),
    2,
  )
}

///|
test "qualified inheritance uses explicit group and inherited group metadata" {
  let seed = view_register("WRITE", width="16")
    .replace_all(old="<name>R</name>", new="<name>SEED</name>")
    .replace_all(
      old="<addressOffset>0</addressOffset>",
      new="<addressOffset>4</addressOffset>",
    )
  let write = "<register derivedFrom=\"SEED\"><name>R</name><addressOffset>0</addressOffset></register>"
  let extra = "<peripheral><name>Q</name><baseAddress>0x50000000</baseAddress><registers><register derivedFrom=\"P.R\"><name>COPY</name><alternateGroup>WRITE</alternateGroup><addressOffset>0</addressOffset></register></registers></peripheral>"
  let device = @moonsvd.parse(
    view_device(seed + view_register("READ") + write, extra~),
  )
  assert_eq(device.find_view("Q.COPY", Some("WRITE")).unwrap().size, 16)
}

///|
test "expanded array collisions still reject an identical view identity" {
  let array = view_register("READ").replace_all(
    old="<name>R</name>",
    new="<dim>2</dim><dimIncrement>4</dimIncrement><name>R%s</name>",
  )
  let duplicate = view_register("READ").replace_all(
    old="<name>R</name>",
    new="<name>R0</name>",
  )
  try @moonsvd.parse(view_device(array + duplicate)) catch {
    @moonsvd.Invalid(_, _, detail) =>
      assert_true(detail.contains("expanded name collision"))
  } noraise {
    _ => fail("array collision was accepted")
  }
}

///|
test "NUL cannot enter private view keys from XML text or references" {
  for invalid in ["\u0000", "&#0;", "&#x0;"] {
    try @moonsvd.parse(view_device(view_register("READ" + invalid))) catch {
      @moonsvd.Invalid(_, _, _) => ()
    } noraise {
      _ => fail("invalid XML NUL reached view identity")
    }
  }
}

///|
test "a derived owner cannot reuse a cluster name for a grouped register" {
  let extra = "<peripheral derivedFrom=\"P\"><name>Q</name><baseAddress>0x50000000</baseAddress><registers>" +
    view_register("READ") +
    "</registers></peripheral>"
  try
    @moonsvd.parse(
      view_device(
        "<cluster><name>R</name><addressOffset>0</addressOffset></cluster>",
        extra~,
      ),
    )
  catch {
    @moonsvd.Invalid(_, _, detail) =>
      assert_true(detail.contains("incompatible declaration kinds"))
  } noraise {
    _ => fail("mixed declaration kinds were accepted")
  }
}

///|
test "same-name alternate views at another address remain queryable and get a diagnostic" {
  let shifted = view_register("SHIFTED").replace_all(
    old="<addressOffset>0</addressOffset>",
    new="<addressOffset>4</addressOffset>",
  )
  let device = @moonsvd.parse(view_device(view_register("BASE") + shifted))
  assert_eq(device.at(0x40000000UL)[0].alternate_group, Some("BASE"))
  assert_eq(device.at(0x40000004UL)[0].alternate_group, Some("SHIFTED"))
  let diagnostics = device.lint()
  assert_eq(diagnostics.length(), 1)
  assert_eq(diagnostics[0].code, "alternate-group-address")
  assert_eq(diagnostics[0].path, "P.R")
  assert_true(diagnostics[0].message.contains("0x40000004"))
}
