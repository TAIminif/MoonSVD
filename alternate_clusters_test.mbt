///|
fn cluster_document(body : String, extra~ : String = "") -> String {
  "<device><name>D</name><size>32</size><peripherals>" +
  "<peripheral><name>P</name><baseAddress>0x40000000</baseAddress><registers>" +
  body +
  "</registers></peripheral>" +
  extra +
  "</peripherals></device>"
}

///|
fn cluster_register(
  name : String,
  offset~ : Int32 = 0,
  width~ : Int32 = 32,
) -> String {
  "<register><name>\{name}</name><addressOffset>\{offset}</addressOffset><size>\{width}</size></register>"
}

///|
fn cluster_view(
  name : String,
  body : String,
  target~ : String = "",
  offset~ : Int32 = 0,
  dim~ : String = "",
) -> String {
  let alternate = if target == "" {
    ""
  } else {
    "<alternateCluster>\{target}</alternateCluster>"
  }
  "<cluster>\{dim}<name>\{name}</name>\{alternate}<addressOffset>\{offset}</addressOffset>\{body}</cluster>"
}

///|
test "alternate clusters can have different nested layouts at the same addresses" {
  let base = cluster_view(
    "BASE",
    cluster_view("NEST", cluster_register("WORD")),
  )
  let view = cluster_view(
    "VIEW",
    cluster_register("LOW", width=16) +
    cluster_register("HIGH", offset=2, width=16),
    target="BASE",
  )
  let device = @moonsvd.parse(cluster_document(base + view))
  assert_eq(device.at(0x40000000UL).map(reg => reg.path), [
    "P.BASE.NEST.WORD", "P.VIEW.LOW",
  ])
  assert_eq(device.at(0x40000002UL).map(reg => reg.path), ["P.VIEW.HIGH"])
  assert_true(device.lint().is_empty())
}

///|
test "cluster views leave overlaps inside a branch and against unrelated registers visible" {
  let a = cluster_view(
    "A",
    cluster_register("FIRST") + cluster_register("SECOND"),
  )
  let b = cluster_view("B", cluster_register("DATA"), target="A")
  let outside = cluster_register("OUTSIDE")
  let findings = @moonsvd.parse(cluster_document(a + b + outside)).lint()
  assert_eq(findings.map(item => item.code), [
    "register-overlap", "register-overlap",
  ])
  assert_eq(findings.map(item => item.path), ["P.A.SECOND", "P.OUTSIDE"])
}

///|
test "cluster alias links resolve transitively and in derived peripherals" {
  let a = cluster_view("A", cluster_register("REG"))
  let b = cluster_view("B", cluster_register("REG"), target="A")
  let c = cluster_view("C", cluster_register("REG"), target="B")
  let child = "<peripheral derivedFrom=\"P\"><name>Q</name><baseAddress>0x50000000</baseAddress></peripheral>"
  let device = @moonsvd.parse(cluster_document(c + a + b, extra=child))
  assert_true(device.lint().is_empty())
  assert_eq(device.index().at(0x50000000UL).length(), 3)
}

///|
test "nested arrays resolve alternateCluster placeholders for each instance" {
  let dim = "<dim>2</dim><dimIncrement>16</dimIncrement><dimIndex>A,B</dimIndex>"
  let a = cluster_view("CORE_%s", cluster_register("REG"), dim~)
  let b = cluster_view(
    "VIEW_%s",
    cluster_register("REG"),
    target="CORE_%s",
    dim~,
  )
  let doc = cluster_document(cluster_view("NEST", a + b, offset=8))
  let device = @moonsvd.parse(doc)
  assert_eq(device.at(0x40000018UL).map(reg => reg.path), [
    "P.NEST.CORE_B.REG", "P.NEST.VIEW_B.REG",
  ])
  assert_true(device.lint().is_empty())
}

///|
test "missing shifted or cyclic cluster targets do not suppress overlap" {
  let missing = cluster_view("A", cluster_register("R"), target="MISSING")
  let plain = cluster_view("B", cluster_register("R"))
  let shifted = cluster_view("A", cluster_register("R"), target="B", offset=2)
  let cyclic_a = cluster_view("A", cluster_register("R"), target="B")
  let cyclic_b = cluster_view("B", cluster_register("R"), target="A")
  for
    (body, invalid) in [
      (missing + plain, ["P.A"]),
      (shifted + plain, ["P.A"]),
      (cyclic_a + cyclic_b, ["P.A", "P.B"]),
    ] {
    let findings = @moonsvd.parse(cluster_document(body)).lint()
    assert_eq(
      findings
      .filter(item => item.code == "alternate-cluster")
      .map(item => item.path),
      invalid,
    )
    assert_eq(
      findings.filter(item => item.code == "register-overlap").length(),
      1,
    )
  }
}
