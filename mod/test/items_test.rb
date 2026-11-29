# Hidden-item X marks on the overworld, with stand-in RPG Maker XP classes (no game needed).
require_relative 'support'

class Game_SelfSwitches
  def initialize = @data = {}
  def [](key) = @data[key] == true
  def []=(key, value)
    @data[key] = value
  end
end
class Game_Event
  attr_reader :id, :name, :x, :y
  def initialize(id, name, x, y) = (@id = id; @name = name; @x = x; @y = y; @erased = false)
  def erase = (@erased = true)
  # Game_Character: 128 real units per tile, display offset in the same units, 4 per pixel; screen_y is the tile's foot.
  def screen_x = (@x * 128 - $game_map.display_x) / 4 + 16
  def screen_y = (@y * 128 - $game_map.display_y) / 4 + 32
end
class Game_Map
  attr_accessor :display_x, :display_y
  attr_reader :map_id, :events
  def initialize(id, events) = (@map_id = id; @events = events.to_h { |e| [e.id, e] }; @display_x = 0; @display_y = 0)
end
class Spriteset_Map; def initialize(vp) = @viewport1 = vp; end
class Scene_Map
  attr_accessor :spriteset, :frames
  def initialize = (@frames = 0; @spriteset = Spriteset_Map.new(Viewport.new(0, 0, 512, 384)))
  def updateSpritesets = (@frames += 1; nil)
end

load MOD
P = PokePalOverlay

def map_with(id, *events) = Game_Map.new(id, events)
def marks = P.instance_variable_get(:@item_sprites)
def visible_marks = marks.select { |s, _| s.visible }.map { |s, _| [s.x, s.y] }

$game_self_switches = Game_SelfSwitches.new
$game_map = map_with(5, Game_Event.new(1, 'HiddenItem', 3, 4), Game_Event.new(2, 'Trainer', 6, 6),
                     Game_Event.new(3, 'HiddenItem', 10, 2), Game_Event.new(4, 'HiddenItem', 1, 1), Game_Event.new(5, 'itemball', 2, 2),
                     Game_Event.new(6, 'NOT A  HIDDEN ITEM FOOL', 5, 5), Game_Event.new(7, 'Hidden Item', 6, 5), Game_Event.new(8, 'hiddenitem', 7, 5),
                     Game_Event.new(9, 'HiddenFlower', 8, 5))
scene = Scene_Map.new
vp = scene.spriteset.instance_variable_get(:@viewport1)

scene.updateSpritesets
check('the scene still updates', 1, scene.frames)
check('one X per uncollected HiddenItem; decoys, variants and item balls get none', [[96, 128], [320, 64], [32, 32]].sort, visible_marks.sort)
check('drawn in the map viewport so it scrolls with the map', true, marks.all? { |s, _| s.viewport.equal?(vp) })
check('under the player and events (z just above the ground tiles)', [1], marks.map { |s, _| s.z }.uniq)
check('one shared bitmap', 1, marks.map { |s, _| s[0] rescue s.bitmap }.map(&:object_id).uniq.size)

# Scrolling moves the marks; without scrolling nothing is touched.
$game_map.display_x = 128 * 2
scene.updateSpritesets
check('marks follow the map scroll', true, visible_marks.include?([96 - 64, 128]))
calls = 0
ev = marks.first[1]
ev.define_singleton_method(:screen_x) { calls += 1; super() }
5.times { scene.updateSpritesets }
check('no per-frame work while the map is still', 0, calls)
before = Sprite::LIVE.size
check('no sprites rebuilt either', before, (scene.updateSpritesets; Sprite::LIVE.size))
check('the event list is not rescanned per frame', true, (
  scanned = 0
  orig = P.method(:hidden_items)
  P.define_singleton_method(:hidden_items) { |*a| scanned += 1; orig.call(*a) }
  10.times { scene.updateSpritesets }
  P.define_singleton_method(:hidden_items, orig)
  scanned.zero?))

# Picking an item up sets self switch A (or erases the event): its X goes away.
$game_self_switches[[5, 1, 'A']] = true
scene.updateSpritesets
check('collected item (self switch A) loses its X', 2, marks.size)
$game_map.events[3].erase
scene.updateSpritesets
check('erased event loses its X', [[32 - 64, 32]], visible_marks)
$game_self_switches[[5, 4, 'E']] = true
scene.updateSpritesets
check('a self switch outside A-D does not count as collected', 1, marks.size)
$game_self_switches[[5, 4, 'C']] = true
scene.updateSpritesets
check('self switch C counts as collected (any of A-D)', 0, marks.size)
$game_self_switches[[5, 4, 'C']] = false
scene.updateSpritesets
check('clearing it brings the X back', 1, marks.size)
%w[B D].each do |k|
  $game_self_switches[[5, 4, k]] = true
  scene.updateSpritesets
  check("self switch #{k} counts as collected", 0, marks.size)
  $game_self_switches[[5, 4, k]] = false
  scene.updateSpritesets
end

# Map transfer: a new map and a new spriteset (Scene_Map#transfer_player rebuilds them).
$game_map = map_with(6, Game_Event.new(1, 'HiddenItem', 0, 0))
scene.spriteset = Spriteset_Map.new(Viewport.new(0, 0, 512, 384))
scene.updateSpritesets
check('new map, new list, new viewport', [[[0, 0]], true], [visible_marks, marks.first[0].viewport.equal?(scene.spriteset.instance_variable_get(:@viewport1))])
check('old sprites disposed', 1, Sprite::LIVE.count { |s| s.bitmap.equal?(P.instance_variable_get(:@item_bmp)) })
$game_self_switches[[5, 4, 'A']] = true
scene.updateSpritesets
check('a switch on the old map leaves this map alone', 1, marks.size)

# Keys: F9 toggles the marks, F6 hides everything, F7 (Reborn's mute key) is left alone.
Input.press!(Input::F7)
scene.updateSpritesets
check('F7 does nothing to the marks', [[0, 0]], visible_marks)
Input.instance_variable_set(:@pressed, nil)
Input.press!(Input::F9)
scene.updateSpritesets
check('F9 hides the marks', [], visible_marks)
Input.press!(Input::F9)
scene.updateSpritesets
check('F9 shows them again', [[0, 0]], visible_marks)
Input.press!(Input::F6)
scene.updateSpritesets
check('F6 hides them too', [], visible_marks)
Input.press!(Input::F6)
scene.updateSpritesets
check('and F6 brings them back', [[0, 0]], visible_marks)

# Off switches and errors.
FileUtils.touch(File.join(PP_DIR, 'disabled'))
P.items_changed
scene.updateSpritesets
check('disabled file: no marks', [], marks)
File.delete(File.join(PP_DIR, 'disabled'))
P.items_changed
scene.updateSpritesets
check('back when the file is gone', 1, marks.size)
$game_map.events[1].define_singleton_method(:screen_x) { raise NoMethodError, 'boom' }
$game_map.display_x = 4
scene.updateSpritesets
check('an error switches the marks off, logs, and cleans up', [true, [], true],
      [P.items_off?, marks, File.read(File.join(PP_DIR, 'overlay_error.log')).include?('boom')])
check('the map keeps running', true, (scene.updateSpritesets; true))
check('the battle overlay is not disabled by it', false, P.instance_variable_get(:@disabled))

puts 'items ok'
