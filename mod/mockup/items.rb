# Prints the fill_rect calls the mod makes for its hidden-item X bitmap (32x32), for the mockup.
require 'json'
require_relative '../test/support'
class Color; attr_reader :c; def initialize(*a) = @c = a; end
class Bitmap
  OPS = []
  def fill_rect(x, y, w, h, col) = OPS << [x, y, w, h, col.c]
end
load MOD
PokePalOverlay.item_bitmap
puts JSON.generate(Bitmap::OPS)
