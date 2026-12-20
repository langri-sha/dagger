def acts: .change.actions;
def kind:
  if acts == ["no-op"] then empty
  elif acts == ["read"] then "read"
  elif acts == ["forget"] then "forget"
  elif acts == ["create"] then "create"
  elif acts == ["update"] then "update"
  elif acts == ["delete"] then "delete"
  elif acts == ["delete", "create"] then "replace"
  elif acts == ["create", "delete"] then "replace-create-first"
  else "unknown" end;
def unknown:
  if type == "boolean" then .
  elif type == "object" or type == "array" then any(.[]; unknown)
  elif type == "null" then false
  else true end;
def changed_attrs:
  (.change.before // {}) as $b | (.change.after // {}) as $a | (.change.after_unknown // {}) as $u
  | ([($b | keys[]), ($a | keys[]), ($u | keys[])] | unique)
  | map(select(($b[.] != $a[.]) or ($u[.] | unknown)))
  | join(",");
def forcing:
  (.change.replace_paths // []) | map(.[0] | select(type == "string")) | unique | join(",");
def detail:
  [ (if kind == "update"
      then (changed_attrs | if . == "" then "(no attribute change)" else "[\(.)]" end)
      else empty end),
    (if kind == "unknown" then "(\(acts | join("+")))" else empty end),
    (if .deposed != null then "(deposed \(.deposed))" else empty end),
    (if (kind | startswith("replace") or . == "delete")
      then ([.action_reason // empty, (forcing | select(. != "") | "by \(.)")] | join(" ")
            | select(. != "") | "(\(.))")
      else empty end) ]
  | join(" ");
def line($k): "\($k) \(.address)" + (detail | if . == "" then "" else " " + . end);

["create", "update", "delete", "replace", "replace-create-first", "read", "drift", "import",
 "forget", "move", "output", "unknown"] as $kinds
| if length != 1 then error("expected one plan document") else .[0] end
| if ((.format_version | type) != "string") or (.format_version | split(".")[0]) != "1" then error("unsupported plan format")
  elif has("planned_values") | not then error("not a plan")
  elif ((.action_invocations // []) | length) > 0 then error("plan has action invocations")
  else . end
| [ (.resource_changes // [])[]
    | . as $r
    | (
        (if ($r | kind) then {k: ($r | kind), line: ($r | line($r | kind))} else empty end),
        (if $r.change.importing != null then {k: "import", line: "import \($r.address)"} else empty end),
        (if $r.previous_address != null then {k: "move", line: "move \($r.address) <- \($r.previous_address)"} else empty end)
      )
  ] as $res
| [ (.resource_drift // [])[]
    | select(.change.actions != ["no-op"])
    | {k: "drift",
       line: ("drift \(.address)"
         + (if .change.actions == ["update"]
              then (changed_attrs | if . == "" then " (no attribute change)" else " [\(.)]" end)
              else " (\(.change.actions | join("+")))" end))} ] as $drift
| [ (.output_changes // {}) | to_entries[]
    | select(.value.actions != ["no-op"])
    | {k: "output", line: "output \(.value.actions | join("+")) \(.key)"} ] as $out
| ($res + $drift + $out) as $all
| if .applyable == true and ($all | length) == 0 then error("an applyable plan with no changes") else . end
| "counts: " + ($kinds | map(. as $k | "\($k)=\([$all[] | select(.k == $k)] | length)") | join(" ")),
  ($kinds[] as $k
    | ([$all[] | select(.k == $k) | .line] | sort)
    | select(length > 0) | "\($k):", (.[] | "  " + .))
