# Runs the real overlay mod's layout code (no game needed) and prints where each rectangle and piece of text goes.
# ruby mod/mockup/layout.rb overlay.json widths.json <free height in px> [width] > layout.json
require 'json'
require_relative '../test/support'
load MOD

overlay = JSON.parse(File.read(ARGV[0]))
widths = JSON.parse(File.read(ARGV[1]))
free = ARGV[2].to_i
PokePalOverlay.define_singleton_method(:icon_available?) { |_t| true } unless ENV['NO_ICONS']
tw = ->(s) { s.to_s.each_char.sum { |c| widths['w'][c] || widths['default'] } }
puts JSON.generate(PokePalOverlay.layout(overlay, tw, free))
