## Derive server standings exclusively from bests on currently approved maps.
import std/[algorithm, json, math, tables]

type
  Standing = ref object
    id, name:string
    updated:int64
    runs:seq[int]
    total,place:int
  Ladder* = object
    people:Table[string,Standing]
    leaders:seq[Standing]

proc weightedPp*(values:openArray[int]):int =
  var best = sorted(values,Descending)
  var weight = 1.0
  var total = 0.0
  for i in 0..<min(50,best.len):
    total += weight*best[i].float
    weight *= 0.95
  int(round(total))

proc rebuild*(ladder:var Ladder, boards:Table[string,JsonNode]) =
  ladder = Ladder()
  for rows in boards.values:
    for row in rows:
      let id = row{"id"}.getStr
      let pp = row{"pp"}.getInt
      if id == "" or pp <= 0: continue
      if id notin ladder.people:
        ladder.people[id] = Standing(id:id)
        ladder.leaders.add ladder.people[id]
      let p = ladder.people[id]
      let updated = row{"updated"}.getBiggestInt
      if p.name.len == 0 or updated > p.updated or (updated == p.updated and row{"name"}.getStr < p.name):
        p.name = row{"name"}.getStr
        p.updated = updated
      p.runs.add pp
  for p in ladder.leaders: p.total = weightedPp(p.runs)
  ladder.leaders.sort(proc(a,b:Standing):int =
    result = cmp(b.total,a.total)
    if result == 0: result = cmp(a.id,b.id))
  for i,p in ladder.leaders:
    p.place = if i > 0 and ladder.leaders[i-1].total == p.total: ladder.leaders[i-1].place else: i+1

proc totalPp*(ladder:Ladder,id:string):int =
  if id in ladder.people: ladder.people[id].total else: 0

proc profile*(ladder:Ladder,id:string):JsonNode =
  if id notin ladder.people: return %*{"pp":0,"place":0,"maps":0}
  let p = ladder.people[id]
  %*{"pp":p.total,"place":p.place,"maps":p.runs.len}

proc topPlayers*(ladder:Ladder,id:string,names:Table[string,string]=default(Table[string,string])):JsonNode =
  result = newJArray()
  for i in 0..<min(ladder.leaders.len,8):
    let p = ladder.leaders[i]
    result.add %*{"name":names.getOrDefault(p.id,p.name),"place":p.place,"pp":p.total,"maps":p.runs.len,"self":p.id==id}
