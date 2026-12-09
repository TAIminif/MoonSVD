///|
fn resolve_cluster_aliases(
  clusters : Map[String, Cluster],
  output : Array[Diagnostic],
) -> Map[String, String?] {
  let roots : Map[String, String?] = Map([])
  let active : Map[String, Bool] = Map([])
  for _, cluster in clusters {
    if cluster.alternate is None || roots.contains(cluster.path) {
      continue
    }
    let chain : Array[Cluster] = []
    let mut current = cluster
    let mut root : String? = None
    for ;; {
      if roots.get(current.path) is Some(cached) {
        root = cached
        break
      }
      if active.contains(current.path) {
        break
      }
      let target = match current.alternate {
        Some(target) => target
        None => {
          root = Some(current.path)
          roots[current.path] = root
          break
        }
      }
      active[current.path] = true
      chain.push(current)
      match clusters.get("\{current.parent}.\{target}") {
        Some(peer) if peer.parent == current.parent &&
          peer.address == current.address => current = peer
        _ => break
      }
    }
    for item in chain {
      roots[item.path] = root
      active.remove(item.path)
      if root is None && item.alternate is Some(target) {
        output.push(
          finding(
            "alternate-cluster",
            item.path,
            item.line,
            "alternateCluster '\{target}' must resolve to a sibling cluster at the same address without a cycle",
          ),
        )
      }
    }
  }
  roots
}

///|
fn shares_cluster_view(
  left : String,
  right : String,
  clusters : Map[String, Cluster],
  roots : Map[String, String?],
) -> Bool {
  if left == right || roots.is_empty() {
    return false
  }
  guard clusters.get(left) is Some(left) && clusters.get(right) is Some(right) else {
    return false
  }
  // Only the first diverging siblings can make the two register branches
  // alternatives. An alias never suppresses collisions within one branch.
  let mut a = left
  let mut b = right
  while a.depth > b.depth {
    guard clusters.get(a.parent) is Some(parent) else { return false }
    a = parent
  }
  while b.depth > a.depth {
    guard clusters.get(b.parent) is Some(parent) else { return false }
    b = parent
  }
  while a.parent != b.parent {
    guard clusters.get(a.parent) is Some(left_parent) &&
      clusters.get(b.parent) is Some(right_parent) else {
      return false
    }
    a = left_parent
    b = right_parent
  }
  a.path != b.path &&
  roots.get(a.path) is Some(Some(root)) &&
  roots.get(b.path) == Some(Some(root))
}
