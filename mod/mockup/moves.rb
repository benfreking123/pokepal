# Runs the real draw_moves with a recording bitmap and prints its rectangles and texts (fight-menu badges).
# ruby mod/mockup/moves.rb '{"index":0,"marks":[["1/2","x1"],null,["x2","x1"],["1/2","1/2"]],"cues":[["Slo","WATER"],["Gal","PSYCHIC"]],"text":"Physical  BP 80  Acc 100"}'
require 'json'
require_relative '../test/support'
load MOD

class Bitmap
  OPS = []
  def fill_rect(x, y, w, h, c) = OPS << ['rect', x, y, w, h, [c.red, c.green, c.blue, c.alpha]]
  def draw_text(x, y, w, h, t, a = 0) = OPS << ['text', x, y, w, h, t, a, font.size, [font.color.red, font.color.green, font.color.blue]]
end
class Color; attr_reader :red, :green, :blue, :alpha; def initialize(r, g, b, a = 255) = (@red = r; @green = g; @blue = b; @alpha = a); end
class Font; attr_accessor :size, :color; end
class Bitmap; def font = (@font ||= Font.new.tap { |f| f.size = 12; f.color = Color.new(0, 0, 0) }); end

spec = JSON.parse(ARGV[0])
P = PokePalOverlay
P.instance_variable_set(:@moves_sprite, Sprite.new(nil))
P.instance_variable_get(:@moves_sprite).bitmap = nil
mv = Struct.new(:x).new(1)
P.define_singleton_method(:details_for) { |*_| spec['text'] }
P.draw_moves(spec['index'], spec['marks'], spec['marks'], nil, spec['cues'])
puts JSON.generate(ops: Bitmap::OPS, y: P.instance_variable_get(:@moves_sprite).y || (384 - 96 - P::MOVES_OY))
