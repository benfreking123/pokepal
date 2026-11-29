# Stand-in RGSS classes shared by the overlay mod tests.
require 'tmpdir'
require 'json'
require 'fileutils'

MOD = File.expand_path('../PokePalOverlay.rb', __dir__)
DIR = Dir.mktmpdir('pokepal-overlay')
PP_DIR = File.join(DIR, 'PokePal')
FileUtils.mkdir_p(PP_DIR)
at_exit { FileUtils.rm_rf(DIR) }

module RTP; def self.getSaveFileName(n) = File.join(DIR, n); end
module Graphics; def self.width = 512; def self.height = 384; end
module Input
  F6 = 1
  F7 = 2
  F9 = 3
  @pressed = nil
  def self.press!(k = F6) = (@pressed = k)
  def self.trigger?(k) = (@pressed == k ? (@pressed = nil; true) : false)
end
class Rect; attr_reader :x, :y, :width, :height; def initialize(x, y, w, h) = (@x = x; @y = y; @width = w; @height = h); end
class Color; def initialize(*a); end; end
class Font; attr_accessor :size, :color; end
class Bitmap
  LIVE = []
  attr_reader :font, :width, :height
  def initialize(w, h = nil)
    @font = Font.new
    @width, @height = w.is_a?(String) ? (w.include?('SWM') ? [32, 240] : [64, 28]) : [w, h]
    @disposed = false
    LIVE << self
  end
  def fill_rect(*a); end
  def draw_text(*a); end
  def blt(*a); end
  def stretch_blt(*a); end
  def text_size(s) = Struct.new(:width, :height).new(s.to_s.length * 7, 14)
  def dispose = (@disposed = true; LIVE.delete(self))
  def disposed? = @disposed
end
class Viewport; attr_accessor :z; def initialize(*a) = (@d = false); def dispose = (@d = true); def disposed? = @d; end
class Sprite
  LIVE = []
  attr_accessor :x, :y, :z, :visible, :bitmap
  attr_reader :viewport
  def initialize(vp = nil) = (@viewport = vp; @d = false; @visible = true; LIVE << self)
  def dispose = (@d = true; LIVE.delete(self))
  def disposed? = @d
end

class Win; attr_accessor :visible; def disposed? = false; end
class PokeBattle_Scene
  attr_reader :sprites, :calls
  def initialize(battle) = (@battle = battle; @sprites = { 'fightwindow' => Win.new.tap { |w| w.visible = false } }; @calls = [])
  def pbFrameUpdate(cw, update_cw = true) = (@calls << :frame; nil)
  def pbGraphicsUpdate(shift = false, oppside = true, playerside = true) = (@calls << :graphics; nil)
  def pbEndBattle(result) = (@calls << :end; result)
  def pbShowBattleStats(b) = (@calls << :stats; nil)
end
class Battle
  attr_accessor :battlers
  def isOnline? = false
  def pbIsOpposing?(i) = i.odd?
end
class OnlineBattle < Battle; def isOnline? = true; end

def check(label, expected, actual)
  raise "#{label}: expected #{expected.inspect}, got #{actual.inspect}" unless expected == actual
end

RULES = { 'chart' => { 'ELECTRIC' => { 'WATER' => 2, 'FLYING' => 2, 'GROUND' => 0, 'GRASS' => 0.5 }, 'ROCK' => { 'FLYING' => 2 }, 'FIRE' => { 'GRASS' => 2, 'WATER' => 0.5 },
                        'GROUND' => { 'FLYING' => 0, 'WATER' => 2 }, 'WATER' => { 'FIRE' => 2 }, 'FLYING' => { 'GRASS' => 2 } },
          'remap' => [{ 'from' => 'DARK', 'to' => 'NORMAL' }], 'failing' => ['ICE'],
          'secondary' => [{ 'on' => 'GROUND', 'add' => 'WATER' }, { 'ids' => ['FLYINGPRESS'], 'add' => 'FLYING' }] }.freeze

def overlay(extra = {})
  { 'schema' => 1, 'rules' => RULES, 'updatedAt' => 'x', 'field' => { 'id' => 'NONE', 'name' => 'No field' },
    'foes' => [{ 'name' => 'Gengar', 'types' => %w[GHOST POISON], 'weak4' => [], 'weak2' => %w[GROUND PSYCHIC] }],
    'picks' => [{ 'name' => 'Umbreon', 'hp' => 100, 'def' => { 'k' => 'immune', 't' => 'PSYCHIC' }, 'off' => { 'm' => 'Foul Play', 'x' => 2, 't' => 'DARK' } }] }.merge(extra)
end

def write_overlay(data, age: 0)
  path = File.join(PP_DIR, 'overlay.json')
  File.write(path, JSON.generate(data))
  t = Time.now - age
  File.utime(t, t, path)
  PokePalOverlay.instance_variable_set(:@mtime, nil)
end

def tick(scene)
  PokePalOverlay.instance_variable_set(:@frames, PokePalOverlay::POLL_FRAMES)
  scene.pbFrameUpdate(nil)
end

def shown? = Sprite::LIVE.any?(&:visible)

