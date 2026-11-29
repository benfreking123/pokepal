# Hotkey macros: engine and the three default actions, with stand-in battle, party and map classes (no game needed).
require_relative 'support'

module Input
  C = 13; B = 12; A = 11; UP = 8; 
  @down = []
  @fired = []
  class << self
    attr_accessor :down
    def update = nil
    def trigger?(k) = false
    def press?(k) = false
    def repeat?(k) = false
    def triggerex?(vk) = @down.include?(vk)
  end
end

class Mon
  attr_accessor :name, :hp, :item
  def initialize(name, hp = 50, item = nil) = (@name = name; @hp = hp; @item = item)
  def isEgg? = false
  def setItem(i) = @item = i
end
class Bat
  attr_accessor :pokemon
  def initialize(pk) = @pokemon = pk
end
class Win
  attr_accessor :index, :visible
  def initialize = (@index = 0; @visible = false)
  def setIndex(i) = @index = i
end

class Battle
  attr_accessor :party, :battlers
  def partyorder = (0..5).to_a
  def pbParty(_i) = @party
  def pbOwnedByAIPartner?(_i) = false
  def pbCanSwitch?(_i, _pos, _msg) = true
end

class PokeBattle_Scene
  attr_accessor :hook, :screens, :moves_asked
  def pbCommandMenu(index) = pbCommandMenuEx(index, [])
  def pbCommandMenuEx(index, _texts, _mode = 0)
    cw = (@sprites['commandwindow'] ||= Win.new)
    cw.index = 0
    40.times do |i|
      Input.update
      pbFrameUpdate(nil)
      @hook&.call(i)
      return cw.index if Input.trigger?(Input::C)
    end
    -2
  end
  def pbFightMenu(_index)
    fw = (@sprites['fightwindow'] ||= Win.new)
    fw.visible = true
    fw.index = 0
    40.times do
      Input.update
      pbFrameUpdate(nil)
      return fw.index.tap { fw.visible = false } if Input.trigger?(Input::C)
    end
    fw.visible = false
    -2
  end
  def pbSwitch(_i, _l, _c) = (@screens = (@screens || 0) + 1; -9)
end
class Scene_Map
  def updateSpritesets = nil
end
$PokemonBag = Class.new do
  attr_reader :stored
  def initialize = (@stored = []; @full = false)
  attr_accessor :full
  def pbCanStore?(_i) = !@full
  def pbStoreItem(i) = @stored << i
end.new
def getItemName(i) = i.to_s.capitalize
class Game_Temp; attr_accessor :message_window_showing; end

load MOD
P = PokePalOverlay
M = P::Macros
FileUtils.rm_f(File.join(PP_DIR, 'overlay_error.log'))

def write_macros(macros, enabled: true)
  path = File.join(PP_DIR, 'macros.json')
  File.write(path, JSON.generate('version' => 1, 'enabled' => enabled, 'macros' => macros))
  t = Time.now + (@bump = (@bump || 0) + 2)
  File.utime(t, t, path)
end

def macro(key, steps, name: 'm', enabled: true) = { 'id' => name, 'name' => name, 'key' => key, 'enabled' => enabled, 'steps' => steps }
def press_at(n, vk) = ->(i) { Input.down = i == n ? [vk] : [] }
def reload!(kind = :battle, scene = nil)
  M.instance_variable_set(:@frames, M::POLL)
  M.poll(kind, scene || PokeBattle_Scene.new(Battle.new))
end
def singleton_clean? = !Input.singleton_class.method_defined?(:pokepal_trigger?) && !Input.singleton_class.method_defined?(:pokepal_update)

def battle_scene(party, active: 0)
  b = Battle.new
  b.party = party
  b.battlers = [Bat.new(party[active])]
  sc = PokeBattle_Scene.new(b)
  sc.sprites['commandwindow'] = Win.new
  sc.sprites['fightwindow'] = Win.new
  sc
end

# ---- config ----
write_macros([macro('1', [{ 'type' => 'flee' }], name: 'run'), macro('2', [{ 'type' => 'bogus' }], name: 'bad'),
              macro('@', [{ 'type' => 'flee' }], name: 'badkey'), macro('3', [{ 'type' => 'flee' }], name: 'off', enabled: false),
              macro('F5', [{ 'type' => 'flee' }], name: 'f5'), macro('F2', [{ 'type' => 'flee' }], name: 'f2'),
              macro('4', [{ 'type' => 'switch_to', 'slot' => 99 }, { 'type' => 'use_move', 'move' => 9, 'next' => true }, { 'type' => 'press', 'button' => 'NOPE' },
                          { 'type' => 'wait', 'frames' => 5000 }], name: 'clamped')])
reload!
check('only valid, enabled macros on supported keys load', %w[run clamped], M.macros.map { |m| m['name'] })
check('numbers are clamped, unknown steps and buttons dropped',
      [[{ 'type' => 'switch_to', 'slot' => 6 }, { 'type' => 'use_move', 'move' => 4, 'next' => true }, { 'type' => 'wait', 'frames' => 600 }]], [M.macros[1]['steps']])
write_macros([macro('1', [{ 'type' => 'flee' }])], enabled: false)
reload!
check('the global switch turns every macro off', [], (M.instance_variable_get(:@enabled) ? M.macros : []))
check('idle: Input is untouched', true, singleton_clean?)

# ---- F-keys go through triggerex?(:F10), and the ones mkxp-z owns are dropped ----
write_macros([macro('F10', [{ 'type' => 'flee' }], name: 'f10'), macro('F11', [{ 'type' => 'press', 'button' => 'B' }], name: 'f11'), macro('F2', [{ 'type' => 'flee' }], name: 'f2'),
              macro('F12', [{ 'type' => 'flee' }], name: 'f12')])
M.instance_variable_set(:@mtime, nil)
reload!
check('F10 and F11 load, F2 and F12 (engine keys) do not', %w[f10 f11], M.macros.map { |m| m['name'] })
sc = battle_scene([Mon.new('Pika')])
sc.hook = press_at(2, :F10)
M.instance_variable_set(:@frames, M::POLL)
check('F10 is read with triggerex?(:F10)', 3, sc.pbCommandMenu(0))
Input.update

# ---- 1. flee ----
write_macros([macro('1', [{ 'type' => 'flee' }], name: 'run')])
sc = battle_scene([Mon.new('Pika'), Mon.new('Eevee')])
sc.hook = press_at(2, '1'.ord)
M.instance_variable_set(:@frames, M::POLL)
check('flee picks Run at the command prompt', 3, sc.pbCommandMenu(0))
Input.update
check('and cleans up its Input hooks', [nil, true], [M.run, singleton_clean?])

sc2 = battle_scene([Mon.new('Pika')])
sc2.hook = press_at(2, '1'.ord)
check('a second press is just another run', 3, sc2.pbCommandMenu(0))
Input.update

# not at the prompt (e.g. during a message): nothing fires, a toast says why
M.instance_variable_set(:@frames, M::POLL)
Input.down = ['1'.ord]
sc.pbFrameUpdate(nil)
Input.down = []
check('outside the command prompt: no run, a toast', [nil, true], [M.run, M.toast_message.to_s.include?('not available')])
check('and no hooks left in Input', true, singleton_clean?)

# ---- 2. switch to slot 2, then use its first move next prompt ----
write_macros([macro('2', [{ 'type' => 'switch_to', 'slot' => 2 }, { 'type' => 'use_move', 'move' => 1, 'next' => true }], name: 'swap')])
party = [Mon.new('Pika'), Mon.new('Eevee'), Mon.new('Snorlax'), Mon.new('Dead', 0)]
sc = battle_scene(party)
sc.hook = press_at(2, '2'.ord)
M.instance_variable_set(:@frames, M::POLL)
cmd = sc.pbCommandMenu(0)
check('switch macro opens the Pokémon command', 2, cmd)
check('the party screen picks slot 2 without being shown', [1, nil], [sc.pbSwitch(0, false, true), sc.screens])
5.times { Input.update }
check('then it arms use-move-1 for that Pokémon', [party[1], 1], [M.armed && M.armed[:pk], M.armed && M.armed[:move]])
check('and removes its hooks', true, singleton_clean?)

sc.instance_variable_get(:@battle).battlers = [Bat.new(party[1])]
cmd = sc.pbCommandMenu(0)
check('next prompt of that Pokémon: Fight is picked', 0, cmd)
check('and its first move is picked in the fight menu', 0, sc.pbFightMenu(0))
Input.update
check('armed state used up', [nil, true], [M.armed, singleton_clean?])

# a different Pokémon's prompt does not use it
write_macros([macro('2', [{ 'type' => 'switch_to', 'slot' => 3 }, { 'type' => 'use_move', 'move' => 3, 'next' => true }])])
sc = battle_scene(party)
sc.hook = press_at(2, '2'.ord)
M.instance_variable_set(:@mtime, nil)
M.instance_variable_set(:@frames, M::POLL)
sc.pbCommandMenu(0)
sc.pbSwitch(0, false, true)
5.times { Input.update }
sc.instance_variable_get(:@battle).battlers = [Bat.new(party[0])]
sc.hook = ->(i) { Input.down = [] }
check('other Pokémon at the prompt: nothing armed fires', -2, sc.pbCommandMenu(0))
sc.instance_variable_get(:@battle).battlers = [Bat.new(party[2])]
sc.pbCommandMenu(0)
check('the chosen Pokémon gets move 3', 2, sc.pbFightMenu(0))

# invalid targets
[[4, 'Dead'], [1, 'Pika'], [6, nil]].each do |slot, who|
  write_macros([macro('2', [{ 'type' => 'switch_to', 'slot' => slot }])])
  M.instance_variable_set(:@mtime, nil)
  sc = battle_scene(party)
  sc.hook = press_at(2, '2'.ord)
  M.instance_variable_set(:@frames, M::POLL)
  r = sc.pbCommandMenu(0)
  check("slot #{slot}: refused, the prompt stays open", [-2, nil, true], [r, M.run, singleton_clean?])
  check("slot #{slot}: says why", true, !M.toast_message.nil?)
end
check('the party screen is not forced when no macro asked', -9, battle_scene(party).pbSwitch(0, false, true))

# battle end drops anything armed
M.instance_variable_set(:@armed, { pk: nil, move: 1 })
sc = battle_scene(party)
sc.pbEndBattle(1)
check('pbEndBattle clears armed moves', nil, M.armed)

# ---- 3. take item (overworld) ----
write_macros([macro('3', [{ 'type' => 'take_item', 'slot' => 2 }], name: 'take')])
M.instance_variable_set(:@mtime, nil)
map = Scene_Map.new
$scene = map
$game_temp = Game_Temp.new
$Trainer = Struct.new(:party).new([Mon.new('Pika'), Mon.new('Eevee', 40, :LEFTOVERS), Mon.new('Snorlax')])
run_map = lambda do |frames = 4|
  M.instance_variable_set(:@frames, M::POLL)
  Input.down = ['3'.ord]
  map.updateSpritesets
  Input.down = []
  frames.times { Input.update; map.updateSpritesets }
end
run_map.call
check('item moves from the Pokémon to the bag', [[:LEFTOVERS], nil], [$PokemonBag.stored, $Trainer.party[1].item])
check('with a toast', 'Took Leftovers from Eevee', M.toast_message)
run_map.call
check('nothing held: no change, says so', [[:LEFTOVERS], true], [$PokemonBag.stored, M.toast_message.to_s.include?('holds nothing')])
$Trainer.party[1].item = :ORANBERRY
$PokemonBag.full = true
run_map.call
check('full bag: the item stays', [:ORANBERRY, true], [$Trainer.party[1].item, M.toast_message.to_s.include?('bag is full')])
$PokemonBag.full = false
$game_temp.message_window_showing = true
run_map.call
check('while a message is showing nothing happens', [:ORANBERRY, true], [$Trainer.party[1].item, M.toast_message.to_s.include?('not available')])
$game_temp.message_window_showing = false
check('take_item is not available in battle', [nil, true], begin
  sc = battle_scene(party)
  sc.hook = press_at(2, '3'.ord)
  M.instance_variable_set(:@frames, M::POLL)
  sc.pbCommandMenu(0)
  [M.run, M.toast_message.to_s.include?('not available')]
end)

# ---- generic steps ----
write_macros([macro('4', [{ 'type' => 'wait', 'frames' => 3 }, { 'type' => 'press', 'button' => 'B' }, { 'type' => 'press', 'button' => 'C' }], name: 'seq')])
M.instance_variable_set(:@mtime, nil)
seen = []
real = Input.method(:trigger?)
M.instance_variable_set(:@frames, M::POLL)
Input.down = ['4'.ord]
map.updateSpritesets
Input.down = []
check('a running macro installs the Input hooks', true, !singleton_clean?)
10.times do
  Input.update
  seen << [Input.trigger?(Input::B), Input.trigger?(Input::C)]
  map.updateSpritesets
end
check('wait 3 frames, then B for one frame, then C for one frame', [[false, false]] * 3 + [[true, false], [false, true]], seen.first(5))
check('and nothing after', [[false, false]], seen.last(1))
check('the hooks are removed afterwards', true, singleton_clean?)
check('press? and repeat? see the injected button too', [true, true], begin
  M.instance_variable_set(:@mtime, nil)
  write_macros([macro('4', [{ 'type' => 'press', 'button' => 'A' }])])
  M.instance_variable_set(:@frames, M::POLL)
  Input.down = ['4'.ord]
  map.updateSpritesets
  Input.down = []
  Input.update
  [Input.press?(Input::A), Input.repeat?(Input::A)].tap { 3.times { Input.update; map.updateSpritesets } }
end)

# a macro cannot be started while another runs
write_macros([macro('4', [{ 'type' => 'wait', 'frames' => 50 }]), macro('5', [{ 'type' => 'press', 'button' => 'C' }])])
M.instance_variable_set(:@mtime, nil)
M.instance_variable_set(:@frames, M::POLL)
Input.down = ['4'.ord]
map.updateSpritesets
first = M.run
Input.down = ['5'.ord]
map.updateSpritesets
check('a second hotkey is ignored while one runs', true, M.run.equal?(first))
Input.down = []
M.reset!
check('reset: clean again', [nil, true], [M.run, singleton_clean?])

# ---- errors switch only the macros off ----
write_macros([macro('4', [{ 'type' => 'flee' }])])
M.instance_variable_set(:@mtime, nil)
M.instance_variable_set(:@frames, M::POLL)
Input.down = ['4'.ord]
sc = battle_scene(party)
sc.define_singleton_method(:sprites) { raise NoMethodError, 'boom' }
sc.hook = nil
Input.define_singleton_method(:triggerex?) { |_vk| raise 'reader exploded' }
M.macros.each { |m| m['read'] = -> { raise 'reader exploded' } }
sc2 = battle_scene(party)
sc2.pbFrameUpdate(nil)
check('an error disables the macros, logs it, and unhooks Input', [true, true, true], [M.failed, File.read(File.join(PP_DIR, 'overlay_error.log')).include?('reader exploded'), singleton_clean?])
check('the overlay itself keeps working', false, P.instance_variable_get(:@disabled))
sc2.pbFrameUpdate(nil)
check('and the macros stay off', nil, M.run)

puts 'macros ok'
