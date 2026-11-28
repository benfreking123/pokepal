# Runs the real overlay mod's layout code (no game needed) and prints where each rectangle and piece of text goes.
# ruby mod/mockup/layout.rb overlay.json widths.json <free height | 'x,y,w,h;x,y,w,h' obstacle rects> > layout.json
require 'json'
require_relative '../test/support'
load MOD

overlay = JSON.parse(File.read(ARGV[0]))
widths = JSON.parse(File.read(ARGV[1]))
PokePalOverlay.define_singleton_method(:icon_available?) { |_t| true } unless ENV['NO_ICONS']
tw = ->(s) { s.to_s.each_char.sum { |c| widths['w'][c] || widths['default'] } }
if ARGV[2].include?(',')
  rects = ARGV[2].split(';').map { |r| r.split(',').map(&:to_i) }
  x, w, free = PokePalOverlay.zone_for(rects)
  puts JSON.generate(PokePalOverlay.layout(overlay, tw, free, x, w))
else
  puts JSON.generate(PokePalOverlay.layout(overlay, tw, ARGV[2].to_i))
end
