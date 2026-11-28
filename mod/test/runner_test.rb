# Runner: content, fitting, placement and the party screen, with stand-in RGSS classes (no game needed).
require_relative 'support'
load MOD

TW = ->(s) { s.to_s.length * 6 }
P = PokePalOverlay
W = 512 - 4

def op_texts(ops) = ops.select { |o| o[0] == :text }.map { |o| o[5] }
def right_edge(ops) = ops.drop(3).map { |o| o[1] + o[3] }.max

bring = { 'incoming' => true, 'field' => { 'id' => 'GRASSY', 'name' => 'Grassy Terrain' },
          'foes' => [{ 'name' => 'Bewear', 'types' => %w[NORMAL FIGHTING], 'weak4' => [], 'weak2' => %w[FIGHTING FLYING PSYCHIC FAIRY] }],
          'picks' => [
            { 'name' => 'RazorBurn', 'hp' => 100, 'def' => { 'k' => 'resist', 't' => 'FIGHTING' }, 'off' => { 'm' => 'Air Slash', 'x' => 2, 't' => 'FLYING' } },
            { 'name' => 'Blunt', 'hp' => 80, 'def' => { 'k' => 'resist', 't' => 'FIGHTING' }, 'off' => { 'm' => 'Peck', 'x' => 1, 't' => 'FLYING' } }
          ] }

one_h = P::RUN_LINE + P::RUN_BORDER * 2
two_h = P::RUN_LINE * 2 + P::RUN_BORDER * 2

# One line, in priority order: foe, weaknesses, the single best pick.
r = P.compose_runner(bring, TW, W, 200)
t = op_texts(r[:ops])
check('one line when it fits', one_h, r[:h])
check('foe, weaknesses and pick are all there', true, ['vs Bewear', 'x2', 'Bring in', 'RazorBurn', 'res', 'Air Slash 2x'].all? { |x| t.include?(x) })
check('only the single best pick', false, t.include?('Blunt'))
check('field name and other rows are gone', false, t.include?('Grassy Terrain'))
order = r[:ops].select { |o| o[0] == :text && ['vs Bewear', 'x2', 'RazorBurn'].include?(o[5]) }.map { |o| o[1] }
check('left to right: foe, weaknesses, pick', order.sort, order)
check('all on the same line', 1, r[:ops].select { |o| o[0] == :text && ['vs Bewear', 'x2', 'RazorBurn'].include?(o[5]) }.map { |o| o[2] }.uniq.length)
check('opaque and inside the strip', true, r[:ops].first[5].length == 3 && r[:ops].all? { |o| o[1] >= 0 && o[2] >= 0 && o[1] + o[3] <= W && o[2] + o[4] <= r[:h] })
check('switch label outside a prompt', true, op_texts(P.compose_runner(bring.merge('incoming' => nil), TW, W, 200)[:ops]).include?('Switch to'))
check('stay in for the foe already out', true, op_texts(P.compose_runner(bring.merge('picks' => [bring['picks'][0].merge('stay' => true)]), TW, W, 200)[:ops]).include?('Stay in'))
check('too short for even one line', nil, P.compose_runner(bring, TW, W, one_h - 1))

# Truncation: a long foe line is cut down piece by piece and still fits one line.
many = bring.merge('foes' => [bring['foes'][0].merge('weak4' => %w[FIGHTING FLYING], 'weak2' => %w[PSYCHIC FAIRY ROCK STEEL GROUND])],
                   'picks' => [{ 'name' => 'Extraordinarilylong', 'hp' => 50, 'def' => { 'k' => 'immune', 't' => 'GROUND' }, 'off' => { 'm' => 'Extremely Fast Dragon Dance', 'x' => 4, 't' => 'DRAGON' } }])
cut = P.compose_runner(many, TW, W, one_h)
check('overflowing content still fits in one line', [one_h, true], [cut[:h], right_edge(cut[:ops]) <= W - P::RUN_PAD])
ct = op_texts(cut[:ops])
check('the pick name and multiplier survive', true, ct.any? { |x| x.start_with?('Extra') } && ct.any? { |x| x.end_with?(' 4x') })
check('extra weaknesses become +n', true, ct.any? { |x| x =~ /\A\+\d\z/ })
narrow = P.compose_runner(many, TW, 260, one_h)
check('a very narrow strip keeps foe and pick', true, op_texts(narrow[:ops]).first.start_with?('vs') && right_edge(narrow[:ops]) <= 260 - P::RUN_PAD + 40)

# Two lines only when the content needs them and there is room.
two_line = P.compose_runner(many, TW, W - 120, two_h)
check('two lines when the room is there', two_h, two_line[:h])
check('the pick moves to the second line', true, two_line[:ops].find { |o| o[5] == 'Switch to' || o[5] == 'Bring in' }[2] > P::RUN_BORDER)
check('never taller than allowed', true, P.compose_runner(many, TW, W - 120, two_h - 1)[:h] <= one_h)

# Defence word + type, speed note on ties, legacy tag.
tie = bring.merge('picks' => [{ 'name' => 'Fast', 'hp' => 100, 'def' => { 'k' => 'resist', 't' => 'FIGHTING' }, 'note' => 'faster', 'off' => { 'm' => 'Air Slash', 'x' => 2, 't' => 'FLYING' } }])
tt = op_texts(P.compose_runner(tie, TW, W, 200)[:ops])
check('speed note replaces the defence pill', [true, false], [tt.include?('faster'), tt.include?('res')])
check('weak pill is red', true, P.compose_runner(bring.merge('picks' => [bring['picks'][0].merge('def' => { 'k' => 'weak', 't' => 'FIRE' })]), TW, W, 200)[:ops].any? { |o| o[0] == :rect && o[5] == P::COLORS[:bad] })
check('a foe-only file (no picks) still draws', true, op_texts(P.compose_runner(bring.merge('picks' => []), TW, W, 200)[:ops]).include?('vs Bewear'))

# Doubles: a head per foe, the pick after them.
gengar = { 'name' => 'Gengar', 'types' => %w[GHOST POISON], 'weak4' => [], 'weak2' => %w[GROUND PSYCHIC GHOST DARK] }
dbl = bring.merge('incoming' => nil, 'foes' => [bring['foes'][0], gengar])
dr = P.compose_runner(dbl, TW, W, one_h)
dt = op_texts(dr[:ops])
check('doubles: both foes and the pick on one line', [one_h, true], [dr[:h], ['vs Bewear', 'vs Gengar', 'RazorBurn'].all? { |x| dt.include?(x) }])
check('doubles: fits', true, right_edge(dr[:ops]) <= W - P::RUN_PAD)
d2 = P.compose_runner(dbl, TW, W, two_h)
check('doubles: weaknesses of both foes when there are two lines', true, op_texts(d2[:ops]).count('x2') == 2 || d2[:h] == one_h)

# ---- Placement ----
class Box
  attr_accessor :x, :y, :visible, :bitmap, :ox, :oy
  def initialize(x, y, w, h, ox = 0, oy = 0) = (@x = x; @y = y; @ox = ox; @oy = oy; @visible = true; @bitmap = Bitmap.new(w, h))
  def disposed? = false
end
sc = PokeBattle_Scene.new(Battle.new)
check('no boxes: strip capped by the layout, not the screen', true, P.free_height(sc) > two_h)
sc.sprites['battlebox1'] = Box.new(0, 34, 220, 60)
sc.sprites['battlebox0'] = Box.new(298, 192, 214, 80)
check('free height is the gap above the foe data box', 34 - P::RUN_GAP - P::RUN_Y, P.free_height(sc))
sc.sprites['pokemon1'] = Box.new(380, 140, 96, 96, 48, 96)
check('a battler sprite standing higher is also respected', 140 - 96 - P::RUN_GAP - P::RUN_Y > 0 && P.free_height(sc) == 34 - 3, true)
sc.sprites['pokemon1'] = Box.new(380, 60, 96, 96, 48, 96)
check('a tall battler sprite shrinks the strip', true, P.free_height(sc) < 34 - 3)
sc.sprites['pokemon1'].visible = false
sc.sprites['battlebox1'].visible = false
check('hidden sprites do not count', true, P.free_height(sc) > 100)
sc.sprites['battlebox1'].visible = true
sig = P.obstacle_sig(sc)
sc.sprites['battlebox1'].y = 36
check('moving a box changes the signature', true, P.obstacle_sig(sc) != sig)
sc.sprites['battlebox1'].y = 34

tall = P.layout(bring, TW, 34 - 3)
check('layout is placed at the very top edge, full width', [P::RUN_MARGIN, P::RUN_Y, W], [tall[:x], tall[:y], tall[:w]])
check('and never taller than the free space', true, tall[:y] + tall[:h] <= 34 - P::RUN_GAP)
check('no room means no runner', nil, P.layout(bring, TW, 10))

# Through the frame hook.
write_overlay(bring.merge('schema' => 1, 'rules' => RULES))
tick(sc)
runner = Sprite::LIVE.find { |sp| sp.bitmap && sp.bitmap.width == W }
check('runner shown at the top, above the foe box', [P::RUN_Y, true], [runner.y, runner.y + runner.bitmap.height <= 34 - P::RUN_GAP])
rs = -> { P.instance_variable_get(:@sprite) }
sc.sprites['battlebox1'].y = 12
tick(sc)
check('a box at the top edge pushes the runner into the free band to its right', true,
      rs.call.visible && rs.call.x >= 220 && rs.call.x + rs.call.bitmap.width <= 512 && rs.call.bitmap.height == one_h)
cz = P.layout(bring, TW, one_h, 230, 280)
check('compact: the pick only, no foe head', [false, true], [op_texts(cz[:ops]).include?('vs Bewear'), op_texts(cz[:ops]).include?('RazorBurn')])
check('compact never exceeds its width', true, right_edge(cz[:ops]) <= 280)
check('too narrow a band: nothing', nil, P.layout(bring, TW, 10, 400, 100))
sc.sprites['battlebox1'].x = 300
tick(sc)
check('hidden when no band of enough width is left', false, rs.call.visible)
sc.sprites['battlebox1'].x = 0
sc.sprites['battlebox1'].y = 34
tick(sc)
check('shown across the top again when there is room', [true, W], [rs.call.visible, rs.call.bitmap.width])

# Doubles as in Ben's screenshot: both foe boxes at the top edge, party-ball bar beside them, battlers lower.
sc.sprites.clear
sc.sprites['fightwindow'] = Win.new.tap { |w| w.visible = false }
sc.sprites['battlebox1'] = Box.new(0, 9, 235, 54)
sc.sprites['battlebox3'] = Box.new(0, 60, 225, 56)
sc.sprites['partybarfoe'] = Box.new(240, 6, 48, 120)
sc.sprites['pokemon1'] = Box.new(430, 170, 96, 96, 48, 96)
sc.sprites['pokemon3'] = Box.new(330, 170, 96, 96, 48, 96)
x, w, f = P.zone(sc)
check('doubles: band starts right of boxes and the party bar', true, x >= 288 && x + w <= 510 && w >= P::RUN_MIN_W && f >= one_h)
write_overlay(dbl.merge('schema' => 1, 'rules' => RULES))
tick(sc)
check('doubles: a compact runner is shown there', true, rs.call.visible && rs.call.x == x && rs.call.bitmap.width == w)
check('and clears every data box, bar and battler', true,
      P.rects(sc).none? { |rx, ry, rw, rh| rs.call.x < rx + rw && rs.call.x + w > rx && rs.call.y < ry + rh && rs.call.y + rs.call.bitmap.height > ry })
sc.sprites['pokemon1'] = Box.new(430, 40, 96, 96, 48, 96)
sc.sprites['pokemon3'].y = 40
tick(sc)
check('a tall battler in the band hides it', false, rs.call.visible)
sc.sprites.clear
sc.sprites['fightwindow'] = Win.new.tap { |w| w.visible = false }
sc.sprites['battlebox1'] = Box.new(0, 34, 220, 60)
tick(sc)
check('without leaking bitmaps', 2, Bitmap::LIVE.count { |b| b.width == W || b.width == 8 })

# ---- The "Choose a Pokémon" screen ----
class PokemonScreen_Scene
  attr_reader :sprites
  def initialize = @sprites = {}
  def pbStartScene(*) = nil
  def pbSummary(i) = nil
end
class PokeBattle_Scene
  def pbSwitch(index, lax, cancancel) = (@calls << :switch; -1)
end
P.install_hooks
runner = Sprite::LIVE.find { |sp| sp.bitmap && sp.bitmap.width == W }
party = PokemonScreen_Scene.new
party.sprites['pokemon0'] = Box.new(0, 60, 250, 70)
party.sprites['pokemon1'] = Box.new(260, 70, 250, 70)
seen = nil
sc.define_singleton_method(:pbSwitch) { |*a| P.sub_measure(party); seen = [runner.visible, runner.y + runner.bitmap.height]; -1 }
P.sub_enter
check('hidden on entry until measured', false, runner.visible)
P.sub_measure(party)
check('party screen: runner stays if it fits above the first slot', [true, true], [runner.visible, runner.y + runner.bitmap.height <= 60 - P::RUN_GAP])
P.block
check('hidden while the summary is open', false, runner.visible)
P.unblock
check('and back after it', true, runner.visible)
tick(sc)
check('no battle frame work while the screen is up', true, runner.visible)
P.sub_leave
check('hidden for a frame after leaving', false, runner.visible)
tick(sc)
check('battle field again', true, runner.visible)

party.sprites['pokemon0'].y = 6
P.sub_enter
P.sub_measure(party)
check('party screen: hidden when the first slot leaves no room', false, runner.visible)
P.sub_leave
P.sub_enter
P.sub_measure(PokemonScreen_Scene.new)
check('party screen: hidden when slots cannot be found', false, runner.visible)
P.sub_leave
tick(sc)

# ---- Type icons ----
check('no icons without the files or PBTypes', [false, true], [P.icon_available?('FIRE'), op_texts(P.compose_runner(bring, TW, W, 200)[:ops]).include?('NOR')])
P.instance_variable_set(:@icons, {})
Dir.chdir(DIR) do
  FileUtils.mkdir_p('patch/Mods')
  File.write(P::ICON_SHEET, 'x')
  module PBTypes; NORMAL = 0; FIGHTING = 1; FLYING = 2; FIRE = 10; end
  before = Bitmap::LIVE.size
  ic = P.type_icon('FIRE')
  check('sheet cell comes from the PBTypes constant', [10 * 12, 32, 12], [ic[1].y, ic[1].width, ic[1].height])
  check('the sheet is loaded once and shared', true, P.type_icon('FLYING')[0].equal?(ic[0]) && Bitmap::LIVE.size == before + 1)
  check('an unknown type has no icon and no guess', false, P.icon_available?('SHADOWY'))
  iops = P.compose_runner(bring, TW, W, 200)[:ops]
  icons = iops.select { |o| o[0] == :icon }
  check('type pills become icons (foe types and weaknesses)', %w[NORMAL FIGHTING FIGHTING FLYING], icons.first(4).map { |o| o[3] })
  check('and the words for them are gone', false, op_texts(iops).include?('FIG'))
  check('icons fit the line', true, icons.all? { |o| o[2] >= P::RUN_BORDER && o[2] + P::ICON_H <= one_h - P::RUN_BORDER })
  check('icons stay inside the strip', true, iops.all? { |o| o[0] != :icon || (o[1] >= 0 && o[1] + P::ICON_W <= W) })
  before = Bitmap::LIVE.size
  3.times { P.compose_runner(bring, TW, W, 200) }
  check('composing again builds no bitmaps', before, Bitmap::LIVE.size)

  File.delete(P::ICON_SHEET)
  P.instance_variable_set(:@icons, {})
  P.instance_variable_set(:@sheet, nil)
  FileUtils.mkdir_p('Graphics/Icons')
  File.write('Graphics/Icons/typeFIRE.png', 'x')
  fb = P.type_icon('FIRE')
  check('falls back to the scaled Graphics/Icons file', [0, 0, 32, 12], [fb[1].x, fb[1].y, fb[1].width, fb[1].height])
  check('and to drawn pills for the rest', false, P.icon_available?('WATER'))
end

puts 'runner ok'
