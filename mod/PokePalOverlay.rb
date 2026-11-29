# PokePal overlay: draws a small battle panel from the overlay.json that PokePal writes. Delete this file to uninstall.
# The panel only draws; PokePal computes the content. To switch it off without uninstalling, set ENABLED below to
# false, or create an empty file named "disabled" in the PokePal folder next to the save (the bridge honours it too).
# On the overworld it marks each uncollected hidden item with a small X on the ground (F9 toggles them).
# F6 shows and hides the panel (and the X marks) in game. In the fight menu it also marks each of your moves with its effectiveness
# against the foes' visible types, and shows the selected move's category, power and accuracy.
module PokePalOverlay
  ENABLED = true unless const_defined?(:ENABLED, false)
  VERSION = '1.0.0' unless const_defined?(:VERSION, false)
  SCHEMA = 1 unless const_defined?(:SCHEMA, false)
  # The file's modification time is checked every POLL_FRAMES frames (about 6 times a second at 40 fps); the file
  # is only read and parsed when that time changed.
  POLL_FRAMES = 6 unless const_defined?(:POLL_FRAMES, false)
  # Set to true to append timing lines to <save dir>\PokePal\overlay_timing.log (how old the file was when drawn).
  DEBUG = false unless const_defined?(:DEBUG, false)
  STALE_SECONDS = 5 unless const_defined?(:STALE_SECONDS, false)
  # The panel sits at the top right, or the top left when that is blocked, and shrinks (fewer rows) rather than cover
  # a Pokémon's data box or the message box. Change these if it covers something else on your setup.
  RUN_MARGIN = 2 unless const_defined?(:RUN_MARGIN, false)
  RUN_Y = 1 unless const_defined?(:RUN_Y, false)
  RUN_GAP = 2 unless const_defined?(:RUN_GAP, false)
  RUN_LINE = 14 unless const_defined?(:RUN_LINE, false)
  RUN_BORDER = 2 unless const_defined?(:RUN_BORDER, false)
  RUN_PAD = 5 unless const_defined?(:RUN_PAD, false)
  RUN_MIN_W = 150 unless const_defined?(:RUN_MIN_W, false)
  RUN_CHIP_H = 12 unless const_defined?(:RUN_CHIP_H, false)
  # Fight menu move markers (x2, x4, 1/2, 1/4, x0). Set to false to keep only the battle panel.
  MOVE_MARKS = true unless const_defined?(:MOVE_MARKS, false)
  # Survives F12 soft resets, which re-run every script in the same Ruby VM.
  HOOKED = {} unless const_defined?(:HOOKED, false)

  # Small JSON reader so the mod needs no gems (the game's Ruby may not ship the json library).
  module Json
    class Error < StandardError; end

    def self.parse(text)
      @s = text.to_s.dup.force_encoding('UTF-8')
      @i = 0
      v = value
      ws
      raise Error, 'trailing data' if @i < @s.length
      v
    end

    def self.ws
      @i += 1 while @i < @s.length && " \t\r\n".include?(@s[@i])
    end

    def self.value
      ws
      c = @s[@i]
      case c
      when '{' then object
      when '[' then array
      when '"' then string
      when 't' then literal('true', true)
      when 'f' then literal('false', false)
      when 'n' then literal('null', nil)
      else number
      end
    end

    def self.literal(word, v)
      raise Error, 'bad literal' unless @s[@i, word.length] == word
      @i += word.length
      v
    end

    def self.number
      m = /\A-?\d+(\.\d+)?([eE][-+]?\d+)?/.match(@s[@i..])
      raise Error, 'bad number' unless m
      @i += m[0].length
      m[1] || m[2] ? m[0].to_f : m[0].to_i
    end

    def self.string
      @i += 1
      out = +''
      loop do
        c = @s[@i]
        raise Error, 'unterminated string' if c.nil?
        @i += 1
        break if c == '"'
        if c == '\\'
          e = @s[@i]
          @i += 1
          case e
          when 'n' then out << "\n"
          when 't' then out << "\t"
          when 'r' then out << "\r"
          when 'b' then out << "\b"
          when 'f' then out << "\f"
          when 'u'
            out << [@s[@i, 4].hex].pack('U')
            @i += 4
          else out << e.to_s
          end
        else
          out << c
        end
      end
      out
    end

    def self.array
      @i += 1
      out = []
      ws
      if @s[@i] == ']'
        @i += 1
        return out
      end
      loop do
        out << value
        ws
        c = @s[@i]
        @i += 1
        break if c == ']'
        raise Error, 'bad array' unless c == ','
      end
      out
    end

    def self.object
      @i += 1
      out = {}
      ws
      if @s[@i] == '}'
        @i += 1
        return out
      end
      loop do
        ws
        raise Error, 'bad key' unless @s[@i] == '"'
        k = string
        ws
        raise Error, 'bad object' unless @s[@i] == ':'
        @i += 1
        out[k] = value
        ws
        c = @s[@i]
        @i += 1
        break if c == '}'
        raise Error, 'bad object' unless c == ','
      end
      out
    end
  end

  # Every game-specific call lives here (Reborn 19.5.0).
  module Game
    # Battle.rb:363 (false) and Online/Battle_Online.rb:30 (true); same check as the bridge.
    def self.online?(battle)
      return true if battle.respond_to?(:isOnline?) && battle.isOnline?
      battle.class.ancestors.any? { |k| k.name.to_s =~ /Online/ }
    end

    # RTP.rb:80-82
    def self.save_dir
      File.dirname(RTP.getSaveFileName('Game.rxdata'))
    end

    # Kernel.pbMapInterpreterRunning?: an event (dialogue, cutscene) is running.
    def self.map_busy?
      respond_to?(:pbMapInterpreterRunning?, true) ? !!pbMapInterpreterRunning? : false
    end

    def self.toggle_pressed?
      Input.const_defined?(:F6) && Input.trigger?(Input::F6)
    end

    # Battle_Scene.rb:1719 pbShowWindow shows the fight menu by making "fightwindow" visible.
    def self.fight_menu_open?(scene)
      w = scene.sprites['fightwindow']
      !!(w && !w.disposed? && w.visible)
    end

    # Battle_Scene.rb:218 FightMenuDisplay (battler, index, zButton readers) is the scene's "fightwindow".
    def self.fight_menu(scene)
      w = scene.sprites['fightwindow']
      w && !w.disposed? && w.visible && w.respond_to?(:battler) ? w : nil
    end

    # The moves the buttons show: the battler's, or its Z-moves while the Z button is pressed (Battle_Scene.rb:392-409).
    def self.menu_moves(menu)
      b = menu.battler
      return [] unless b && b.moves
      moves = b.moves.to_a.dup
      if menu.zButton == 2 && b.zmoves
        b.zmoves.each_with_index { |z, i| moves[i] = z unless z.nil? }
      end
      moves.first(4)
    end

    # Foes still in the fight, by battler index. Battle_Scene.rb:2859 uses pbIsOpposing?(index).
    def self.foes(battle)
      battle.battlers.compact.select { |b| battle.pbIsOpposing?(b.index) && b.pokemon && b.hp.to_i > 0 }
    end

    # The same foes in the order their data boxes stand on screen, top first (Battle_Scene.rb sprites
    # "battlebox<index>"). The battler index order is not the screen order in doubles.
    def self.foes_on_screen(scene, battle)
      sp = scene.respond_to?(:sprites) ? scene.sprites : {}
      foes(battle).each_with_index.sort_by do |b, i|
        box = sp["battlebox#{b.index}"]
        [box && box.respond_to?(:y) ? box.y.to_i : 1_000, i]
      end.map(&:first)
    end

    def self.foe_cue(b)
      name = b.respond_to?(:name) ? b.name : (b.pokemon.respond_to?(:name) ? b.pokemon.name : '')
      name = name.to_s
      [name[0, 3], b.type1.to_s]
    end

    # Same rule as the bridge: an Illusion foe's real types must not leak.
    def self.foe_types(b)
      effects = b.respond_to?(:effects) ? b.effects : nil
      return nil if effects.is_a?(Hash) && effects[:Illusion]
      [b.type1, b.type2].compact.uniq.map(&:to_s)
    end

    # Battle_Scene.rb:432 pbType(battler, type) is the move's type after Hidden Power, -ate abilities and field changes.
    def self.move_type(move, battler)
      move.pbType(battler, move.type).to_s
    end

    # Battle_Move.rb:13 category is :physical, :special or :status; :190-206 betterCategory(type) also covers
    # Glitch, where the category follows the type. Z-moves keep the base move's category (Battle_Move.rb:51).
    def self.category(move, type = nil)
      return 'Status' if move.respond_to?(:pbIsStatus?) ? move.pbIsStatus? : move.category.to_s == 'status'
      c = move.respond_to?(:betterCategory) && type ? move.betterCategory(type.to_sym) : move.category
      c = c.to_s.downcase
      %w[physical special].include?(c) ? c.capitalize : nil
    end

    def self.battle_of(scene)
      scene.instance_variable_get(:@battle)
    end
  end

  @disabled = false
  @shown = true
  @scene = nil
  @viewport = nil
  @sprite = nil
  @data = nil
  @drawn = nil
  @mtime = nil
  @frames = POLL_FRAMES
  @last_frame = nil
  @checked_scene = nil
  @data_version = 0
  @drawn_version = nil
  @drawn_sig = nil
  @measure = nil
  @tw = nil
  @path = nil
  @m_version = nil
  @m_bid = nil
  @m_z = nil
  @m_idx = nil
  @blocked = 0
  @sub = nil
  @fits = false
  @online_scene = nil
  @ended_scene = nil
  @has_data = false
  @moves = nil
  @moves_sprite = nil
  @moves_drawn = nil
  @moves_off = false
  @marks = nil
  @marks_key = nil

  def self.dir
    @dir ||= File.join(Game.save_dir, 'PokePal')
  end

  def self.timing(text)
    return unless DEBUG
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'overlay_timing.log'), 'a') { |f| f.puts("#{Time.now.strftime('%H:%M:%S.%L')} #{text}") }
  rescue StandardError
    nil
  end

  def self.log_error(e)
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'overlay_error.log'), 'a') do |f|
      f.puts("#{Time.now} #{e.class}: #{e.message}")
      f.puts((e.backtrace || []).first(5).join("\n"))
    end
  rescue StandardError
    nil
  end

  def self.safely
    return if @disabled
    yield
  rescue StandardError => e
    @disabled = true
    log_error(e)
    begin
      dispose
    rescue StandardError
      nil
    end
  end

  def self.dispose
    @measure.dispose if @measure && !@measure.disposed?
    @sprite.bitmap.dispose if @sprite && !@sprite.disposed? && @sprite.bitmap && !@sprite.bitmap.disposed?
    @sprite.dispose if @sprite && !@sprite.disposed?
    @viewport.dispose if @viewport && !@viewport.disposed?
    @moves_sprite.bitmap.dispose if @moves_sprite && !@moves_sprite.disposed? && @moves_sprite.bitmap && !@moves_sprite.bitmap.disposed?
    @moves_sprite.dispose if @moves_sprite && !@moves_sprite.disposed?
    @sprite = @viewport = @scene = @data = @drawn = @mtime = @drawn_version = @drawn_sig = @measure = @tw = nil
    @moves_sprite = @moves_drawn = @marks = @marks_key = nil
    @frames = POLL_FRAMES
    @checked_scene = nil
    @m_bid = @m_version = nil
    @has_data = false
    @fits = false
    @sub = nil
  end

  def self.switched_off?
    !ENABLED || File.exist?(File.join(dir, 'disabled'))
  end

  def self.read
    path = (@path ||= File.join(dir, 'overlay.json'))
    mtime = File.mtime(path)
    return nil if Time.now - mtime > STALE_SECONDS
    return @data if mtime == @mtime
    @mtime = mtime
    @data_version += 1
    timing("read file age=#{((Time.now - mtime) * 1000).round}ms")
    parsed = Json.parse(File.binread(path))
    @data = parsed.is_a?(Hash) && parsed['schema'] == SCHEMA ? parsed : nil
  rescue SystemCallError, Json::Error
    nil
  end

  # ---- Panel: layout as a list of drawing operations (pure, so tests and mockups can run it without the game) ----
  CHIP_H = 14 unless const_defined?(:CHIP_H, false)

  COLORS = {
    white: [248, 248, 248], gold: [255, 214, 102], grey: [168, 172, 190], shadow: [24, 26, 40],
    frame_out: [8, 8, 16], frame_mid: [226, 228, 240], frame_in: [92, 96, 120], body: [34, 38, 58],
    stripe_a: [48, 53, 78], stripe_b: [41, 45, 68], divider: [78, 84, 112],
    good: [44, 150, 72], great: [24, 128, 56], bad: [196, 60, 52], even: [92, 96, 118], poor: [196, 110, 44], none: [112, 44, 44], blue: [60, 112, 200],
    hp_good: [72, 200, 72], hp_mid: [232, 200, 48], hp_low: [224, 72, 56], hp_back: [20, 22, 34]
  }.freeze unless const_defined?(:COLORS, false)

  # The game's type colours (Pokémon Essentials gen 5 palette); unknown types are grey.
  TYPE_COLORS = {
    'NORMAL' => [168, 168, 120], 'FIGHTING' => [192, 48, 40], 'FLYING' => [168, 144, 240], 'POISON' => [160, 64, 160],
    'GROUND' => [224, 192, 104], 'ROCK' => [184, 160, 56], 'BUG' => [168, 184, 32], 'GHOST' => [112, 88, 152],
    'STEEL' => [184, 184, 208], 'FIRE' => [240, 128, 48], 'WATER' => [104, 144, 240], 'GRASS' => [120, 200, 80],
    'ELECTRIC' => [248, 208, 48], 'PSYCHIC' => [248, 88, 136], 'ICE' => [152, 216, 216], 'DRAGON' => [112, 56, 248],
    'DARK' => [112, 88, 72], 'FAIRY' => [238, 153, 172]
  }.freeze unless const_defined?(:TYPE_COLORS, false)

  def self.type_abbr(t)
    t.to_s[0, 3].upcase
  end

  def self.type_color(t)
    TYPE_COLORS[t.to_s.upcase] || COLORS[:even]
  end

  # Shortens text with ".." until it fits; `tw` measures a string in pixels.
  def self.fit(tw, text, max)
    text = text.to_s
    return text if tw.call(text) <= max
    text = text[0, text.length - 1] while text.length > 1 && tw.call(text + '..') > max
    text + '..'
  end

  def self.mult_label(x)
    x = x.to_f
    return '0x' if x == 0
    return "#{x.to_i}x" if x >= 1 && x == x.to_i
    format('%g', x) + 'x'
  end

  def self.mult_color(x)
    x = x.to_f
    return COLORS[:none] if x == 0
    return COLORS[:great] if x >= 4
    return COLORS[:good] if x > 1
    return COLORS[:even] if x == 1
    COLORS[:poor]
  end

  # ---- Type icons: the SWM sheet (32x12 cells in PBTypes id order, what the data box tags use), else the game's
  # Graphics/Icons/type<TYPE>.png scaled to 32x12, else drawn pills. Built once and kept. ----
  ICON_W = 32 unless const_defined?(:ICON_W, false)
  ICON_H = 12 unless const_defined?(:ICON_H, false)
  ICON_SHEET = 'patch/Mods/SWM - TypeBattleIcons.png' unless const_defined?(:ICON_SHEET, false)
  @icons = {}
  @sheet = nil

  # The index comes from the game's own PBTypes constants, never from a list kept here.
  def self.type_index(t)
    return nil unless defined?(::PBTypes)
    name = t.to_s.upcase.to_sym
    return nil unless ::PBTypes.const_defined?(name)
    i = ::PBTypes.const_get(name)
    i.is_a?(Integer) ? i : nil
  rescue StandardError
    nil
  end

  def self.icon_sheet
    @sheet = nil if @sheet && @sheet.disposed?
    return @sheet if @sheet
    return nil unless File.exist?(ICON_SHEET)
    bmp = Bitmap.new(ICON_SHEET)
    if bmp.width == ICON_W && bmp.height % ICON_H == 0
      @sheet = bmp
    else
      bmp.dispose
      nil
    end
  end

  def self.type_icon(t)
    key = t.to_s.upcase
    e = @icons[key]
    return (e || nil) if e == false || (e && !e[0].disposed?)
    @icons[key] = build_icon(key)
    @icons[key] || nil
  end

  def self.build_icon(key)
    idx = type_index(key)
    sheet = idx && icon_sheet
    return [sheet, Rect.new(0, idx * ICON_H, ICON_W, ICON_H)] if sheet && (idx + 1) * ICON_H <= sheet.height
    path = "Graphics/Icons/type#{key}.png"
    return false unless File.exist?(path)
    src = Bitmap.new(path)
    bmp = Bitmap.new(ICON_W, ICON_H)
    bmp.stretch_blt(Rect.new(0, 0, ICON_W, ICON_H), src, Rect.new(0, 0, src.width, src.height))
    src.dispose
    [bmp, Rect.new(0, 0, ICON_W, ICON_H)]
  rescue StandardError
    false
  end

  def self.icon_available?(t)
    !type_icon(t).nil?
  end

  def self.type_chip_w(tw, t)
    icon_available?(t) ? ICON_W : [tw.call(type_abbr(t)) + 6, 26].max
  end

  # A type pill: the game's icon when there is one, else a drawn pill. Returns its width.
  def self.type_chip(ops, tw, x, y, t, border = nil, width = nil, h = CHIP_H)
    if icon_available?(t)
      ops << [:rect, x - 1, y, ICON_W + 2, h, border] if border
      ops << [:icon, x, y + (h - ICON_H) / 2, t.to_s.upcase]
      ICON_W
    else
      chip(ops, tw, x, y, type_abbr(t), type_color(t), width, border, h)
    end
  end

  def self.chip(ops, tw, x, y, label, rgb, width = nil, border = nil, h = CHIP_H)
    w = width || [tw.call(label) + 4, 22].max
    ops << [:rect, x, y, w, h, border || COLORS[:frame_out]]
    ops << [:rect, x + 1, y + 1, w - 2, h - 2, rgb]
    ops << [:text, x, y + (h - CHIP_H) / 2, w, CHIP_H, label, 1, :white]
    w
  end

  # ---- Runner: one slim strip along the top edge, in the free band above the foe's data box. Segments, by
  # priority: "vs <foe>" + its types, its weaknesses, then the best pick (who to send, how it defends, its best
  # move). It is dropped piece by piece to fit one line, or spread over two when there is room. ----
  def self.def_word(pick)
    df = pick['def']
    return nil unless df.is_a?(Hash)
    case df['k']
    when 'weak' then ['weak', COLORS[:bad]]
    when 'immune' then ['imm', COLORS[:blue]]
    when 'resist' then ['res', COLORS[:good]]
    else ['even', COLORS[:even]]
    end
  end

  def self.run_def(ops, tw, x, y, pick)
    h = RUN_CHIP_H
    if pick['note']
      return chip(ops, tw, x, y, pick['note'], pick['note'] == 'faster' ? COLORS[:good] : COLORS[:poor], nil, nil, h)
    end
    word, rgb = def_word(pick)
    return 0 unless word
    ww = chip(ops, tw, x, y, word, rgb, nil, nil, h)
    df = pick['def']
    return ww unless df['t']
    ww + 1 + type_chip(ops, tw, x + ww + 1, y, df['t'], nil, nil, h)
  end

  def self.run_off(ops, tw, x, y, pick, max_w)
    o = pick['off']
    return 0 unless o.is_a?(Hash) && max_w > 24
    mult = mult_label(o['x'])
    name = o['m'] ? o['m'].to_s : type_abbr(o['t'])
    label = "#{fit(tw, name, max_w - 6 - tw.call(" #{mult}"))} #{mult}"
    chip(ops, tw, x, y, label, mult_color(o['x']), nil, nil, RUN_CHIP_H)
  end

  # "vs Name" and its type icons, starting at x on the line whose top is y. Returns the new x.
  def self.run_head(ops, tw, f, x, y, name_w)
    name = fit(tw, "vs #{f['name']}", name_w)
    ops << [:text, x, y, name_w, RUN_LINE, name, 0, :white]
    x += tw.call(name) + 4
    cy = y + (RUN_LINE - RUN_CHIP_H) / 2
    Array(f['types']).each { |t| x += type_chip(ops, tw, x, cy, t, nil, nil, RUN_CHIP_H) + 2 }
    x
  end

  # x4 then x2 icons; `limit` caps how many show, with "+n" for the rest.
  def self.run_weak(ops, tw, f, x, y, limit)
    cy = y + (RUN_LINE - RUN_CHIP_H) / 2
    shown = 0
    total = Array(f['weak4']).length + Array(f['weak2']).length
    [['x4', Array(f['weak4']), :gold], ['x2', Array(f['weak2']), :white]].each do |label, types, color|
      next if types.empty? || shown >= limit
      ops << [:text, x, y, 18, RUN_LINE, label, 0, color]
      x += tw.call(label) + 2
      types.each do |t|
        break if shown >= limit
        x += type_chip(ops, tw, x, cy, t, color == :gold ? COLORS[:gold] : nil, nil, RUN_CHIP_H) + 2
        shown += 1
      end
      x += 3
    end
    if total > shown
      more = "+#{total - shown}"
      ops << [:text, x, y, 24, RUN_LINE, more, 0, :grey]
      x += tw.call(more) + 3
    end
    x
  end

  def self.run_pick(ops, tw, d, p, x, y, opts)
    label = d['incoming'] ? (p['stay'] ? 'Stay in' : 'Bring in') : 'Switch to'
    label = opts[:short] ? (d['incoming'] ? 'In' : 'To') : label
    ops << [:text, x, y, 60, RUN_LINE, label, 0, :grey]
    x += tw.call(label) + 3
    name = fit(tw, p['name'], opts[:name_w])
    ops << [:text, x, y, opts[:name_w], RUN_LINE, name, 0, p['stay'] ? :gold : :white]
    x += tw.call(name) + 4
    cy = y + (RUN_LINE - RUN_CHIP_H) / 2
    x += run_def(ops, tw, x, cy, p) + 3 if opts[:def]
    x += run_off(ops, tw, x, cy, p, opts[:move_w]) + 2 if opts[:move_w] > 0
    x
  end

  def self.run_divider(ops, x, y)
    ops << [:rect, x, y + 2, 1, RUN_LINE - 4, COLORS[:divider]]
    x + 6
  end

  # One attempt: returns [ops, right_edge] for `lines` lines (1 or 2) using the given options. Line one holds the
  # foes (their weaknesses too when there is one foe or a second line); the pick goes on the same line or the next.
  def self.run_attempt(d, tw, lines, opts)
    foes = Array(d['foes']).first(2)
    pick = Array(d['picks']).first
    ops = []
    x = RUN_PAD
    top = RUN_BORDER
    weak = foes.length > 1 ? [opts[:weak], 3].min : opts[:weak]
    foes.each do |f|
      x = run_head(ops, tw, f, x, top, opts[:foe_w])
      x = run_weak(ops, tw, f, x, top, weak) if foes.length == 1 || lines > 1
      x = run_divider(ops, x, top) if foes.length > 1 || (pick && lines == 1)
    end
    right = x
    if pick
      px, py = lines > 1 ? [RUN_PAD, top + RUN_LINE] : [x, top]
      right = [right, run_pick(ops, tw, d, pick, px, py, opts)].max
    end
    [ops, right]
  end

  RUN_TRIES = [
    { foe_w: 150, weak: 9, name_w: 70, move_w: 96, def: true },
    { foe_w: 120, weak: 9, name_w: 64, move_w: 70, def: true },
    { foe_w: 110, weak: 5, name_w: 56, move_w: 60, def: true },
    { foe_w: 90, weak: 3, name_w: 52, move_w: 50, def: true },
    { foe_w: 80, weak: 2, name_w: 48, move_w: 0, def: true },
    { foe_w: 70, weak: 0, name_w: 44, move_w: 0, def: false, short: true }
  ].freeze unless const_defined?(:RUN_TRIES, false)

  # Builds the runner for a strip `max_h` tall and `width` wide. Prefers one line; two lines only when the full
  # content does not fit on one and the free height allows them. Returns nil when not even one line fits.
  def self.compose_runner(d, tw, width, max_h)
    return nil if Array(d['foes']).empty? && Array(d['picks']).empty?
    one = RUN_LINE + RUN_BORDER * 2
    two = RUN_LINE * 2 + RUN_BORDER * 2
    return nil if max_h < one
    inner = width - RUN_PAD
    plan = [[1, 0], [1, 1], [2, 0], [1, 2], [1, 3], [1, 4], [1, 5]]
    plan.reject! { |lines, _| lines == 2 && max_h < two }
    ops = nil
    h = one
    plan.each_with_index do |(lines, i), n|
      ops, right = run_attempt(d, tw, lines, RUN_TRIES[i])
      h = lines == 2 ? two : one
      break if right <= inner || n == plan.length - 1
    end
    frame = [
      [:rect, 0, 0, width, h, COLORS[:frame_out]], [:rect, 1, 1, width - 2, h - 2, COLORS[:frame_mid]],
      [:rect, 2, 2, width - 4, h - 4, COLORS[:body]]
    ]
    { w: width, h: h, ops: frame + ops }
  end

  # ---- Placement: the strip above the data boxes (Battle_Scene.rb: sprites "battlebox0".."battlebox3", set up from
  # PBScene::PLAYERBOX_*/FOEBOX_* constants) and the battler sprites ("pokemon0".."pokemon3"). It spans the whole
  # width, so the free height is the top of whichever of those sits highest. ----
  BOX_KEYS = %w[battlebox0 battlebox1 battlebox2 battlebox3].freeze unless const_defined?(:BOX_KEYS, false)
  BATTLER_KEYS = %w[pokemon0 pokemon1 pokemon2 pokemon3].freeze unless const_defined?(:BATTLER_KEYS, false)

  BAR_KEYS = %w[partybarfoe partybarplayer].freeze unless const_defined?(:BAR_KEYS, false)

  def self.live?(b)
    b && !b.disposed? && b.visible && b.bitmap && !b.bitmap.disposed?
  end

  # Screen rectangles the runner must stay clear of: data boxes, battler sprites (origin at their feet) and the
  # party-ball bars, as [x, y, w, h].
  def self.rects(scene)
    sp = scene.respond_to?(:sprites) ? scene.sprites : nil
    out = []
    return out unless sp
    BOX_KEYS.each { |k| b = sp[k]; out << [b.x.to_i, b.y.to_i, b.bitmap.width, b.bitmap.height] if live?(b) }
    BAR_KEYS.each { |k| b = sp[k]; out << [b.x.to_i, b.y.to_i, b.bitmap.width, b.bitmap.height] if live?(b) }
    BATTLER_KEYS.each do |k|
      b = sp[k]
      out << [b.x.to_i - b.ox.to_i, b.y.to_i - b.oy.to_i, b.bitmap.width, b.bitmap.height] if live?(b)
    end
    out
  end

  def self.free_height(scene)
    top = rects(scene).map { |r| r[1] }.min || Graphics.height
    top - RUN_GAP - RUN_Y
  end

  # Where the runner goes: [x, width, free height]. Normally the whole top edge. Where the data boxes start at the
  # edge (doubles), the free band is to the right of them: there a compact, pick-only runner is used.
  def self.zone(scene)
    zone_for(rects(scene))
  end

  def self.zone_for(all)
    full = Graphics.width - RUN_MARGIN * 2
    free = (all.map { |r| r[1] }.min || Graphics.height) - RUN_GAP - RUN_Y
    one = RUN_LINE + RUN_BORDER * 2
    return [RUN_MARGIN, full, free] if free >= one
    bottom = RUN_Y + one + RUN_GAP
    band, rest = all.partition { |_x, y, _w, h| y < bottom && y + h > RUN_Y }
    left = band.map { |x, _y, w, _h| x + w }.max.to_i + RUN_GAP
    width = Graphics.width - RUN_MARGIN - left
    return [left, 0, free] if width < RUN_MIN_W
    [left, width, [(rest.map { |r| r[1] }.min || Graphics.height) - RUN_GAP - RUN_Y, one].min]
  end

  # A cheap number that changes when something under the strip appears, moves or goes away.
  def self.obstacle_sig(scene)
    sig = 1
    rects(scene).each { |x, y, w, _h| sig = (sig * 31 + y * 7 + x + w) & 0xFFFFFF }
    sig
  end

  def self.layout(d, tw, free, x = RUN_MARGIN, width = Graphics.width - RUN_MARGIN * 2)
    return nil if width < RUN_MIN_W
    compact = width < Graphics.width - RUN_MARGIN * 2
    data = compact ? d.merge('foes' => []) : d
    run = compose_runner(data, tw, width, [free, compact ? RUN_LINE + RUN_BORDER * 2 : RUN_LINE * 2 + RUN_BORDER * 2].min)
    run && run.merge(x: x, y: RUN_Y)
  end


  # ---- Drawing ----
  def self.set_font(bmp)
    if respond_to?(:pbSetSmallFont, true)
      pbSetSmallFont(bmp)
    else
      bmp.font.size = 13
    end
  end

  def self.measurer
    @measure = nil if @measure && @measure.disposed?
    unless @measure
      @measure = Bitmap.new(8, 8)
      set_font(@measure)
    end
    @tw ||= ->(text) { @measure.text_size(text.to_s).width }
  end

  def self.rgb(c, a = 255)
    Color.new(c[0], c[1], c[2], a)
  end

  def self.draw_op(bmp, op)
    case op[0]
    when :rect
      bmp.fill_rect(op[1], op[2], op[3], op[4], rgb(op[5])) if op[3] > 0 && op[4] > 0
    when :icon
      e = type_icon(op[3])
      bmp.blt(op[1], op[2], e[0], e[1]) if e
    when :text
      _, x, y, w, h, text, align, color = op
      bmp.font.color = rgb(COLORS[:shadow])
      bmp.draw_text(x + 1, y + 1, w, h, text, align)
      bmp.font.color = rgb(COLORS[color])
      bmp.draw_text(x, y, w, h, text, align)
    end
  end

  # Draws the runner for `free` pixels of height; hides the sprite when nothing fits. Returns the layout or nil.
  def self.draw(d, free, x = RUN_MARGIN, width = Graphics.width - RUN_MARGIN * 2)
    measurer
    lay = layout(d, @tw, free, x, width)
    @fits = !lay.nil?
    return nil unless lay
    old = @sprite.bitmap
    bmp = Bitmap.new(lay[:w], lay[:h])
    set_font(bmp)
    lay[:ops].each { |op| draw_op(bmp, op) }
    @sprite.bitmap = bmp
    @sprite.x = lay[:x]
    @sprite.y = lay[:y]
    old.dispose if old && !old.disposed?
    lay
  end

  def self.ensure_sprite(scene)
    return if @sprite && !@sprite.disposed? && @scene.equal?(scene)
    dispose
    @scene = scene
    @ended_scene = nil
    @viewport = Viewport.new(0, 0, Graphics.width, Graphics.height)
    @viewport.z = 100_000
    @sprite = Sprite.new(@viewport)
    @sprite.x = RUN_MARGIN
    @sprite.y = RUN_Y
    @sprite.visible = false
    @moves_sprite = Sprite.new(@viewport)
    @moves_sprite.x = 0
    @moves_sprite.y = Graphics.height - 96 - MOVES_OY
    @moves_sprite.visible = false
  end

  # Runs every frame from the scene's frame and graphics updates (message waits only call the latter), so the
  # steady state does no file access, parsing, allocation or redrawing: it counts frames, checks F6, and every
  # POLL_FRAMES frames looks at the file's modification time.
  def self.frame(scene)
    fc = Graphics.respond_to?(:frame_count) ? Graphics.frame_count : nil
    return if fc && fc == @last_frame
    @last_frame = fc
    return if @sub || @ended_scene.equal?(scene) || @online_scene.equal?(scene)
    unless @checked_scene.equal?(scene)
      @checked_scene = scene
      battle = Game.battle_of(scene)
      return if battle.nil?
      dispose if @scene && !@scene.equal?(scene)
      @checked_scene = scene
      if Game.online?(battle)
        @online_scene = scene
        return
      end
      @online_scene = nil
    end
    Macros.poll(:battle, scene)
    if Game.toggle_pressed?
      @shown = !@shown
      @frames = POLL_FRAMES
    end
    @frames += 1
    polled = @frames >= POLL_FRAMES
    if polled
      @frames = 0
      if switched_off?
        dispose if @sprite
        return
      end
      d = read
      if d && @shown
        mt = @mtime
        ensure_sprite(scene)
        @mtime = mt
        @data = d
        sig = obstacle_sig(scene)
        if @drawn_version != @data_version || @drawn_sig != sig
          draw(d, *zone(scene).values_at(2, 0, 1))
          @drawn_version = @data_version
          @drawn_sig = sig
        end
        @has_data = true
      else
        @has_data = false
      end
    end
    return unless @sprite && !@sprite.disposed?
    vis = @has_data && @fits && @shown && @blocked == 0 && !Game.fight_menu_open?(scene)
    @sprite.visible = vis if @sprite.visible != vis
    update_moves(scene, polled)
  end

  PILL_W = 27 unless const_defined?(:PILL_W, false)
  PILL_H = 13 unless const_defined?(:PILL_H, false)

  def self.moves_off?
    !MOVE_MARKS || @moves_off ||
      (defined?(::FightMenuButtons) && (::FightMenuButtons.method_defined?(:showMoveEffectivenessStatus) ||
                                         ::FightMenuButtons.private_method_defined?(:showMoveEffectivenessStatus)))
  end

  # A move's multiplier against one foe's visible types, from the rules PokePal sent (the game's chart with the
  # field's changes applied). Only types are used: never abilities, items or moves of the foe.
  def self.effectiveness(rules, type, move_id, category, foe_types)
    return 0.0 if Array(rules['failing']).include?(type)
    atk = type
    r = Array(rules['remap']).find { |x| x['from'] == type }
    atk = r['to'] if r
    chart = rules['chart'] || {}
    cell = ->(a, d) { ((chart[a] || {})[d] || 1).to_f }
    total = foe_types.inject(1.0) { |m, d| m * cell.call(atk, d) }
    Array(rules['secondary']).each do |x|
      next if x['on'] && x['on'] != type
      next if x['ids'] && !x['ids'].include?(move_id)
      next if x['cat'] && x['cat'] != category.to_s.downcase
      opts = x['add'] ? [x['add']] : Array(x['oneOf'])
      next if opts.empty?
      total *= opts.map { |t| foe_types.inject(1.0) { |m, d| m * cell.call(t, d) } }.max
    end
    total
  end

  def self.label(mult)
    return 'x0' if mult <= 0
    return '1/4' if mult <= 0.25
    return '1/2' if mult < 1
    return 'x1' if mult == 1
    mult <= 2 ? 'x2' : 'x4'
  end

  def self.marks_for(moves, battler, foes, rules)
    moves.map do |m|
      next nil if m.nil?
      type = Game.move_type(m, battler)
      cat = Game.category(m, type)
      next nil if cat == 'Status'
      id = m.move.to_s
      foes.map do |f|
        ft = Game.foe_types(f)
        ft ? label(effectiveness(rules, type, id, cat, ft)) : '?'
      end
    end
  end

  def self.details_for(move, battler = nil)
    return nil if move.nil?
    cat = Game.category(move, battler ? Game.move_type(move, battler) : nil)
    parts = []
    parts << cat if cat
    parts << (move.basedamage.to_i > 0 ? "BP #{move.basedamage.to_i}" : nil) if cat != 'Status'
    if move.respond_to?(:accuracy)
      acc = move.accuracy.to_i
      parts << (acc > 0 ? "Acc #{acc}" : 'Acc ---')
    end
    parts.compact.join('  ')
  end

  PILL_COLORS = {
    'x4' => [30, 140, 60], 'x2' => [50, 160, 80], 'x1' => [90, 90, 105],
    '1/2' => [200, 110, 40], '1/4' => [190, 70, 40], 'x0' => [70, 40, 40], '?' => [90, 90, 105]
  }.freeze unless const_defined?(:PILL_COLORS, false)

  MOVES_H = 104 unless const_defined?(:MOVES_H, false)
  MOVES_OY = 8 unless const_defined?(:MOVES_OY, false)
  CUE_W = 19 unless const_defined?(:CUE_W, false)
  STACK_W = 22 unless const_defined?(:STACK_W, false)
  STACK_H = 12 unless const_defined?(:STACK_H, false)

  # `cues` (doubles) holds [3 letters, type] per mark in the same order: the marks are then stacked vertically at
  # the button's top-right, top foe on top, each led by its foe's tag in the foe's type colour.
  def self.draw_moves(index, moves, marks, battler, cues = nil)
    key = [index, marks, cues, details_for(moves[index], battler)]
    return if key == @moves_drawn
    @moves_drawn = key
    old = @moves_sprite.bitmap
    bmp = Bitmap.new(Graphics.width, MOVES_H)
    bmp.font.size = 11
    marks.each_with_index do |m, i|
      next if m.nil? || m.empty?
      bx = (i % 2 == 0 ? 4 : 192)
      by = (i / 2 == 0 ? 6 : 48) + MOVES_OY + 1
      if cues && m.length > 1
        m.each_with_index { |lab, j| draw_stacked(bmp, bx + 192 - 6, by + j * STACK_H, lab, cues[j]) }
        next
      end
      x = bx + 192 - 4 - m.length * PILL_W
      m.each_with_index do |lab, j|
        c = PILL_COLORS[lab] || PILL_COLORS['x1']
        px = x + j * PILL_W
        bmp.fill_rect(px, by, PILL_W - 2, PILL_H, Color.new(0, 0, 0, 200))
        bmp.fill_rect(px + 1, by + 1, PILL_W - 4, PILL_H - 2, Color.new(c[0], c[1], c[2], 255))
        bmp.font.color = Color.new(255, 255, 255)
        bmp.draw_text(px, by - 1, PILL_W - 2, PILL_H, lab, 1)
      end
    end
    text = key[3]
    if text
      bmp.font.size = 13
      bmp.font.color = Color.new(0, 0, 0, 220)
      bmp.draw_text(327, 1, Graphics.width - 330, 17, text, 1)
      bmp.font.color = Color.new(255, 255, 255)
      bmp.draw_text(326, 0, Graphics.width - 330, 17, text, 1)
    end
    @moves_sprite.bitmap = bmp
    old.dispose if old && !old.disposed?
  end

  def self.draw_stacked(bmp, right, y, lab, cue)
    c = PILL_COLORS[lab] || PILL_COLORS['x1']
    x = right - CUE_W - STACK_W
    t = cue ? type_color(cue[1]) : COLORS[:even]
    bmp.fill_rect(x, y, CUE_W + STACK_W, STACK_H - 1, Color.new(0, 0, 0, 220))
    bmp.fill_rect(x + 1, y + 1, CUE_W - 1, STACK_H - 3, Color.new(t[0], t[1], t[2], 255))
    bmp.fill_rect(x + CUE_W + 1, y + 1, STACK_W - 2, STACK_H - 3, Color.new(c[0], c[1], c[2], 255))
    bmp.font.size = 10
    bmp.font.color = Color.new(255, 255, 255)
    bmp.draw_text(x + 1, y - 1, CUE_W - 1, STACK_H, cue ? cue[0] : '', 1) if cue
    bmp.draw_text(x + CUE_W, y - 1, STACK_W, STACK_H, lab, 1)
    bmp.font.size = 11
  end

  def self.hide_moves
    @moves_sprite.visible = false if @moves_sprite.visible
  end

  def self.update_moves(scene, polled)
    return unless @moves_sprite && !@moves_sprite.disposed?
    menu = nil
    unless moves_off?
      menu = Game.fight_menu(scene) if @has_data && @shown && @blocked == 0
      rules = @data && @data['rules']
      menu = nil unless rules.is_a?(Hash)
    end
    return hide_moves unless menu
    begin
      battler = menu.battler
      bid = battler.object_id
      z = menu.zButton
      idx = menu.index
      if bid != @m_bid || z != @m_z || idx != @m_idx || @data_version != @m_version
        t0 = DEBUG ? Time.now : nil
        battle = Game.battle_of(scene)
        moves = Game.menu_moves(menu)
        if bid != @m_bid || z != @m_z || @data_version != @m_version || polled
          foes = Game.foes_on_screen(scene, battle)
          @marks = marks_for(moves, battler, foes, rules)
          @cues = foes.length > 1 ? foes.map { |f| Game.foe_cue(f) } : nil
        end
        @m_bid = bid
        @m_z = z
        @m_idx = idx
        @m_version = @data_version
        draw_moves(idx, moves, @marks, battler, @cues)
        timing("moves redraw #{((Time.now - t0) * 1000).round(1)}ms") if t0
      end
      @moves_sprite.visible = true unless @moves_sprite.visible
    rescue StandardError => e
      @moves_off = true
      log_error(e)
      hide_moves
    end
  end

  def self.block
    @blocked += 1
    @sprite.visible = false if @sprite && !@sprite.disposed?
  end

  def self.unblock
    @blocked -= 1 if @blocked > 0
    @sprite.visible = true if @sub && @fits && @blocked == 0 && @sprite && !@sprite.disposed?
  end

  # The "Choose a Pokémon" screen (PokeBattle_Scene#pbSwitch, Battle_Scene.rb:3392) is not the battle field and no
  # battle frame hook runs while it is up. The runner stays only if it fits above the first party slot
  # (PokemonScreen_Scene sprites "pokemon0".."pokemon5"); otherwise it is hidden until the screen closes.
  def self.sub_enter
    @sub = :party
    @fits = false
    @sprite.visible = false if @sprite && !@sprite.disposed?
  end

  def self.sub_measure(party_scene)
    return unless @sub == :party && @data && @sprite && !@sprite.disposed?
    sp = party_scene.instance_variable_get(:@sprites)
    top = nil
    sp.each do |k, b|
      next unless k.to_s =~ /\Apokemon\d\z/ && b && !b.disposed? && b.visible
      top = b.y.to_i if top.nil? || b.y.to_i < top
    end if sp.respond_to?(:each)
    return if top.nil?
    draw(@data, top - RUN_GAP - RUN_Y)
    @sprite.visible = @fits && @blocked == 0
  end

  def self.sub_leave
    @sub = nil
    @drawn_sig = nil
    @sprite.visible = false if @sprite && !@sprite.disposed?
  end

  # ---- Hidden items: a small X on the ground under every uncollected hidden item on the current map ----
  # Detection is the Itemfinder's (Reborn Scripts\Items.rb:445 pbClosestHiddenItem): map events named exactly
  # "HiddenItem" with none of self switches A-D set. Picking one up sets self switch A (the event's own script after
  # Kernel.pbItemBall); an erased event is skipped too. The list is built once per map and rebuilt only when a self switch is set or an
  # event is erased; each frame only moves the sprites when the map scrolls.
  ITEM_MARKS = true unless const_defined?(:ITEM_MARKS, false)
  # F9: F7 is Reborn's mute key (Scripts\Controls.rb:46); F9 is only bound under $DEBUG (Scene_Map.rb:209).
  ITEM_KEY = :F9 unless const_defined?(:ITEM_KEY, false)
  HIDDEN_ITEM_NAME = 'HiddenItem' unless const_defined?(:HIDDEN_ITEM_NAME, false)
  COLLECTED_SWITCHES = %w[A B C D].freeze unless const_defined?(:COLLECTED_SWITCHES, false)
  MARK_Z = 1 unless const_defined?(:MARK_Z, false)
  @items_on = true
  @items_dirty = true
  @items_map = nil
  @items_vp = nil
  @item_sprites = []
  @item_bmp = nil
  @items_view = nil

  def self.hidden_items(map, self_switches)
    return [] unless map && map.respond_to?(:events)
    map.events.values.select do |ev|
      ev.respond_to?(:name) && ev.name == HIDDEN_ITEM_NAME && !ev.instance_variable_get(:@erased) &&
        COLLECTED_SWITCHES.none? { |k| self_switches[[map.map_id, ev.id, k]] }
    end.sort_by(&:id)
  end

  # Spriteset_Map keeps its map viewport as @viewport1 (or the class variable @@viewport1 in later Essentials).
  def self.map_viewport(scene)
    ss = scene.respond_to?(:spriteset) ? scene.spriteset : nil
    return nil unless ss
    vp = ss.instance_variable_get(:@viewport1)
    vp ||= ss.class.class_variable_get(:@@viewport1) if ss.class.class_variable_defined?(:@@viewport1)
    vp && !vp.disposed? ? vp : nil
  end

  def self.item_bitmap
    return @item_bmp if @item_bmp && !@item_bmp.disposed?
    @item_bmp = Bitmap.new(32, 32)
    edge = Color.new(24, 16, 16, 230)
    red = Color.new(232, 48, 40, 255)
    (8..23).each do |i|
      [i, 31 - i].each do |x|
        @item_bmp.fill_rect(x - 2, i - 1, 5, 3, edge)
      end
    end
    (8..23).each do |i|
      [i, 31 - i].each { |x| @item_bmp.fill_rect(x - 1, i, 3, 1, red) }
    end
    @item_bmp
  end

  def self.dispose_items
    @item_sprites.each do |s, _ev|
      begin
        s.dispose unless s.disposed?
      rescue StandardError
        nil
      end
    end
    @item_sprites = []
    @item_bmp.dispose if @item_bmp && !@item_bmp.disposed?
    @item_bmp = nil
    @items_vp = nil
    @items_view = :stale
  end

  def self.items_off?
    !ITEM_MARKS || @items_failed
  end

  def self.item_key_pressed?
    Input.const_defined?(ITEM_KEY) && Input.trigger?(Input.const_get(ITEM_KEY))
  end

  # Runs after every Scene_Map#updateSpritesets (once a frame on the overworld).
  def self.map_frame(scene)
    Macros.poll(:map, scene)
    return if items_off?
    if Game.toggle_pressed?
      @shown = !@shown
      @items_view = :stale
    end
    if item_key_pressed?
      @items_on = !@items_on
      @items_view = :stale
    end
    map = $game_map
    vp = map_viewport(scene)
    if vp.nil? || map.nil?
      dispose_items unless @item_sprites.empty?
      return
    end
    if @items_dirty || !@items_map.equal?(map) || !@items_vp.equal?(vp)
      dispose_items
      @items_dirty = false
      @items_map = map
      @items_vp = vp
      unless switched_off?
        @item_sprites = hidden_items(map, $game_self_switches).map do |ev|
          s = Sprite.new(vp)
          s.bitmap = item_bitmap
          s.z = MARK_Z
          [s, ev]
        end
      end
    end
    show = @shown && @items_on
    view = show ? [map.display_x, map.display_y] : nil
    return if view == @items_view
    @items_view = view
    @item_sprites.each do |s, ev|
      s.visible = show
      next unless show
      s.x = ev.screen_x - 16
      s.y = ev.screen_y - 32
    end
  rescue StandardError => e
    @items_failed = true
    log_error(e)
    begin
      dispose_items
    rescue StandardError
      nil
    end
  end

  def self.items_changed
    @items_dirty = true
  end

  MACROS = true unless const_defined?(:MACROS, false)

  # ---- Hotkey macros: press a key, the game runs a sequence of steps (config: macros.json in the PokePal folder,
  # edited in the web app's Macros panel; re-read when its modification time changes). Semantic steps (flee,
  # switch_to, use_move, take_item) only run where they make sense and otherwise toast and stop; generic steps
  # (press, wait) feed the game's own Input. On the first error the macros alone switch off and log. ----
  module Macros
    POLL = 6
    TOAST_FRAMES = 100
    STEP_TIMEOUT = 90
    MAX_FRAMES = 900
    BUTTONS = %w[C B A X Y Z L R UP DOWN LEFT RIGHT].freeze
    TYPES = %w[flee switch_to use_move take_item press wait].freeze
    # mkxp-z itself takes F1 (settings), F2 (FPS) and F12 (reset). F10 is also the debug profiler key under $DEBUG.
    FKEYS = %w[F10 F11].freeze

    @macros = []
    @enabled = true
    @mtime = nil
    @frames = POLL
    @failed = false
    @run = nil
    @inject = nil
    @virtual = false
    @prompt = nil
    @armed = nil
    @switch_to = nil
    @toast = nil
    @toast_left = 0
    @toast_sprite = nil
    @edge = {}

    class << self
      attr_reader :macros, :run, :armed, :failed

      def toast_message = @toast_left > 0 ? @toast : nil

      def off? = @failed || !MACROS

      def path = File.join(PokePalOverlay.dir, 'macros.json')

      def sanitize(raw)
        return [] unless raw.is_a?(Hash) && raw['macros'].is_a?(Array)
        raw['macros'].filter_map do |m|
          next unless m.is_a?(Hash) && m['enabled'] != false && m['key'].is_a?(String) && m['steps'].is_a?(Array)
          steps = m['steps'].filter_map { |s| clean_step(s) }
          next if steps.empty? || !valid_key?(m['key'])
          { 'name' => m['name'].to_s[0, 40], 'key' => m['key'], 'steps' => steps }
        end
      end

      def valid_key?(k) = k =~ /\A([0-9A-Z]|F\d{1,2})\z/ ? true : false

      def clean_step(s)
        return nil unless s.is_a?(Hash) && TYPES.include?(s['type'])
        out = { 'type' => s['type'] }
        case s['type']
        when 'switch_to', 'take_item' then out['slot'] = s['slot'].to_i.clamp(1, 6)
        when 'use_move'
          out['move'] = s['move'].to_i.clamp(1, 4)
          out['next'] = s['next'] == true
        when 'press'
          return nil unless BUTTONS.include?(s['button'])
          out['button'] = s['button']
        when 'wait' then out['frames'] = s['frames'].to_i.clamp(1, 600)
        end
        out
      end

      # Checks the file's modification time every POLL frames; parses it only when that changed.
      def reload
        mt = File.mtime(path)
        @missing = false
        return if mt == @mtime
        @mtime = mt
        raw = PokePalOverlay::Json.parse(File.binread(path))
        @enabled = !(raw.is_a?(Hash) && raw['enabled'] == false)
        @macros = sanitize(raw).map { |m| m.merge('read' => reader(m['key'])) }.select { |m| m['read'] }
      rescue SystemCallError, PokePalOverlay::Json::Error
        @macros = []
        @mtime = nil
        @missing = true
      end

      # A lambda that is true on the frame the key goes down, or nil if this build of the game has no such key.
      def reader(key)
        if key =~ /\AF\d+\z/
          return nil unless FKEYS.include?(key) && Input.respond_to?(:triggerex?)
          sym = key.to_sym
          ->() { Input.triggerex?(sym) }
        else
          vk = key.ord
          if Input.respond_to?(:triggerex?)
            ->() { Input.triggerex?(vk) }
          elsif Input.respond_to?(:pressex?)
            ->() { down = Input.pressex?(vk); fresh = down && !@edge[vk]; @edge[vk] = down; fresh }
          end
        end
      end

      # ---- contexts ----
      def in_prompt?(scene) = @prompt && @prompt[0].equal?(scene)

      def overworld_idle?
        return false unless defined?(::Scene_Map) && $scene.is_a?(::Scene_Map)
        return false if $game_temp.respond_to?(:message_window_showing) && $game_temp.message_window_showing
        !PokePalOverlay::Game.map_busy?
      end

      # ---- firing ----
      # Called every frame from the battle scene's frame hook (:battle) and the map's (:map).
      def poll(kind, scene)
        return if off?
        toast_tick
        return if @run
        @frames += 1
        if @frames >= (@missing ? POLL * 5 : POLL)
          @frames = 0
          reload
        end
        return unless @enabled
        @macros.each do |m|
          next unless m['read'].call
          start(m, kind, scene)
          break
        end
      rescue StandardError => e
        fail!(e)
      end

      def start(m, kind, scene)
        step = m['steps'].find { |s| %w[flee switch_to use_move take_item].include?(s['type']) }
        if step && !context_ok?(step, kind, scene)
          toast("#{m['name'].to_s.empty? ? m['key'] : m['name']}: not available here")
          return
        end
        @run = { name: m['name'], steps: m['steps'], i: 0, wait: nil, st: nil, scene: scene, kind: kind, frames: 0 }
        virtual_on
      end

      def context_ok?(step, kind, scene)
        case step['type']
        when 'take_item' then kind == :map && overworld_idle?
        when 'use_move' then kind == :battle && (step['next'] || in_prompt?(scene) || PokePalOverlay::Game.fight_menu_open?(scene))
        else kind == :battle && in_prompt?(scene)
        end
      end

      # ---- the virtual Input, installed only while a macro runs ----
      def virtual_on
        return if @virtual
        sc = Input.singleton_class
        %i[trigger? press? repeat?].each do |m|
          sc.send(:alias_method, :"pokepal_#{m}", m)
          sc.send(:define_method, m) { |b, *r| PokePalOverlay::Macros.injected?(b) || send(:"pokepal_#{m}", b, *r) }
        end
        sc.send(:alias_method, :pokepal_update, :update)
        sc.send(:define_method, :update) { |*a| send(:pokepal_update, *a); PokePalOverlay::Macros.tick }
        @virtual = true
      end

      def virtual_off
        return unless @virtual
        sc = Input.singleton_class
        %i[trigger? press? repeat? update].each do |m|
          sc.send(:alias_method, m, :"pokepal_#{m}")
          sc.send(:remove_method, :"pokepal_#{m}")
        end
        @virtual = false
        @inject = nil
      end

      def injected?(b) = !@inject.nil? && @inject == b

      def press(name)
        @inject = Input.const_get(name)
      end

      def stop(msg = nil)
        @run = nil
        @switch_to = nil
        virtual_off
        toast(msg) if msg
      end

      # Runs once per Input.update while a macro is active.
      def tick
        @inject = nil
        r = @run
        return virtual_off unless r
        return stop if r[:finish]
        r[:frames] += 1
        return stop('macro stopped (too long)') if r[:frames] > MAX_FRAMES
        step = r[:steps][r[:i]]
        return stop unless step
        res = exec(step, r)
        r[:i] += 1 if res == :next
        if res == :next
          r[:st] = nil
          r[:wait] = nil
          r[:finish] = true if r[:i] >= r[:steps].length
        end
      rescue StandardError => e
        fail!(e)
      end

      def exec(step, r)
        scene = r[:scene]
        r[:st] = (r[:st] || 0)
        r[:st] += 1
        case step['type']
        when 'press'
          press(step['button'])
          :next
        when 'wait'
          r[:wait] ||= step['frames']
          r[:wait] -= 1
          r[:wait] <= 0 ? :next : :stay
        when 'flee'
          return abort_run('Run: only at the battle command menu') unless in_prompt?(scene)
          menu(scene).index = 3
          press('C')
          :next
        when 'switch_to' then exec_switch(step, r, scene)
        when 'use_move' then exec_move(step, r, scene)
        when 'take_item' then exec_take(step)
        else :next
        end
      end

      def abort_run(msg)
        stop(msg)
        :abort
      end

      def menu(scene) = scene.sprites['commandwindow']

      def exec_switch(step, r, scene)
        if r[:st] == 1
          return abort_run('Switch: only at the battle command menu') unless in_prompt?(scene)
          battle = PokePalOverlay::Game.battle_of(scene)
          index = @prompt[1]
          pos = battle.partyorder[step['slot'] - 1 + (battle.pbOwnedByAIPartner?(index) ? 6 : 0)]
          pk = pos && battle.pbParty(index)[pos]
          return abort_run("Switch: no Pokémon in slot #{step['slot']}") unless pk
          return abort_run("#{pk.name} can't battle") if pk.isEgg? || pk.hp.to_i <= 0
          return abort_run("#{pk.name} is already out") if battle.battlers.compact.any? { |b| b.pokemon.equal?(pk) }
          @switch_to = [pos, pk]
          menu(scene).index = 2
          press('C')
          return :stay
        end
        return :next if @switch_to.nil?
        r[:st] > STEP_TIMEOUT ? abort_run('Switch: the party screen did not open') : :stay
      end

      def exec_move(step, r, scene)
        if step['next']
          @armed = { pk: @last_switch_pk, move: step['move'] }
          @last_switch_pk = nil
          return :next
        end
        fight_open = PokePalOverlay::Game.fight_menu_open?(scene)
        if r[:st] == 1 && !fight_open
          return abort_run('Move: only at the battle command menu') unless in_prompt?(scene)
          menu(scene).index = 0
          press('C')
          return :stay
        end
        if fight_open && r[:st] > 2
          fw = scene.sprites['fightwindow']
          fw.setIndex(step['move'] - 1) if fw.respond_to?(:setIndex)
          press('C')
          return :next
        end
        r[:st] > STEP_TIMEOUT ? abort_run('Move: the fight menu did not open') : :stay
      end

      def exec_take(step)
        return abort_run('Take item: only on the map') unless overworld_idle?
        pk = $Trainer && $Trainer.party[step['slot'] - 1]
        return abort_run("Take item: no Pokémon in slot #{step['slot']}") unless pk
        item = pk.item
        return abort_run("#{pk.name} holds nothing") if item.nil? || item == 0
        return abort_run('The bag is full') unless $PokemonBag.pbCanStore?(item)
        $PokemonBag.pbStoreItem(item)
        pk.setItem(nil)
        toast("Took #{getItemName(item)} from #{pk.name}")
        :next
      end

      # ---- battle hooks ----
      def prompt_enter(scene, index)
        @prompt = [scene, index]
      end

      def prompt_leave
        @prompt = nil
      end

      # PokeBattle_Scene#pbCommandMenu: a move armed by the switch macro is picked at its Pokémon's next prompt.
      def prompt_start(scene, index)
        return if off? || @armed.nil? || @run
        battle = PokePalOverlay::Game.battle_of(scene)
        b = battle && battle.battlers[index]
        return unless b && (@armed[:pk].nil? || b.pokemon.equal?(@armed[:pk]))
        move = @armed[:move]
        @armed = nil
        @run = { name: 'armed move', steps: [{ 'type' => 'use_move', 'move' => move, 'next' => false }], i: 0, wait: nil, st: nil,
                 scene: scene, kind: :battle, frames: 0 }
        virtual_on
      end

      # PokeBattle_Scene#pbSwitch: the macro's chosen party index replaces the party screen.
      def switch_choice(scene, index)
        return nil if off? || @switch_to.nil?
        pos, pk = @switch_to
        @switch_to = nil
        @last_switch_pk = pk
        battle = PokePalOverlay::Game.battle_of(scene)
        battle.pbCanSwitch?(index, pos, true) ? pos : -1
      end

      def battle_over
        @armed = nil
        @last_switch_pk = nil
        @prompt = nil
        stop
      end

      # ---- toast ----
      def toast(text)
        @toast = text
        @toast_left = TOAST_FRAMES
        @toast_dirty = true
      end

      def toast_tick
        return if @toast_left <= 0 && @toast_sprite.nil?
        if @toast_left <= 0
          dispose_toast
          return
        end
        draw_toast if @toast_dirty
        @toast_left -= 1
      end

      def draw_toast
        @toast_dirty = false
        dispose_toast
        tw = PokePalOverlay.measurer
        w = [tw.call(@toast) + 16, Graphics.width - 8].min
        @toast_vp = Viewport.new(0, 0, Graphics.width, Graphics.height)
        @toast_vp.z = 100_001
        @toast_sprite = Sprite.new(@toast_vp)
        bmp = Bitmap.new(w, 20)
        PokePalOverlay.set_font(bmp)
        PokePalOverlay.draw_op(bmp, [:rect, 0, 0, w, 20, PokePalOverlay::COLORS[:frame_out]])
        PokePalOverlay.draw_op(bmp, [:rect, 1, 1, w - 2, 18, PokePalOverlay::COLORS[:body]])
        PokePalOverlay.draw_op(bmp, [:text, 0, 2, w, 16, PokePalOverlay.fit(tw, @toast, w - 12), 1, :white])
        @toast_sprite.bitmap = bmp
        @toast_sprite.x = (Graphics.width - w) / 2
        @toast_sprite.y = Graphics.height - 120
      end

      def dispose_toast
        if @toast_sprite && !@toast_sprite.disposed?
          @toast_sprite.bitmap.dispose if @toast_sprite.bitmap && !@toast_sprite.bitmap.disposed?
          @toast_sprite.dispose
        end
        @toast_vp.dispose if @toast_vp && !@toast_vp.disposed?
        @toast_sprite = @toast_vp = nil
      end

      def fail!(e)
        @failed = true
        PokePalOverlay.log_error(e)
        begin
          @run = nil
          virtual_off
          dispose_toast
        rescue StandardError
          nil
        end
      end

      def reset!
        @macros = []
        @mtime = nil
        @frames = POLL
        @missing = false
        @failed = false
        @run = nil
        @armed = nil
        @switch_to = nil
        @last_switch_pk = nil
        virtual_off
        dispose_toast
      end
    end
  end

  # Wraps klass#name by redefining it around the method that is current at load time, the way the bridge does,
  # so it chains with alias-based mods loaded before or after this file and never wraps itself twice. Not
  # Module#prepend: Battle_Clauses.rb aliases methods, and an alias taken over a prepended module recurses.
  def self.wrap(klass, name, before: nil, after: nil, override: nil)
    return false unless klass.method_defined?(name) || klass.private_method_defined?(name)
    key = "#{klass}##{name}"
    current = klass.instance_method(name)
    return true if HOOKED[key] == current
    visibility = if klass.private_method_defined?(name) then :private
                 elsif klass.protected_method_defined?(name) then :protected
                 else :public
                 end
    klass.send(:define_method, name) do |*args, **kwargs, &block|
      if override
        forced = PokePalOverlay.safely { override.call(self, *args) }
        return forced unless forced.nil?
      end
      PokePalOverlay.safely { before.arity == 1 ? before.call(self) : before.call(self, *args) } if before
      begin
        current.bind_call(self, *args, **kwargs, &block)
      ensure
        PokePalOverlay.safely { after.call(self) } if after
      end
    end
    klass.send(visibility, name)
    HOOKED[key] = klass.instance_method(name)
    true
  end

  # Battle_Scene.rb:1680 class PokeBattle_Scene (also reopened in Battle_TestEnvironment.rb:1111),
  # :1890 pbFrameUpdate(cw, update_cw = true), :2473 pbEndBattle(result), :2923 calls pbShowBattleStats
  # (defined outside the copied scripts, so it is wrapped only when present).
  def self.install_hooks
    install_map_hooks
    return unless defined?(::PokeBattle_Scene)
    wrap(::PokeBattle_Scene, :pbFrameUpdate, after: ->(s) { frame(s) })
    wrap(::PokeBattle_Scene, :pbGraphicsUpdate, after: ->(s) { frame(s) })
    wrap(::PokeBattle_Scene, :pbEndBattle, before: ->(s) { @ended_scene = s; Macros.battle_over; dispose })
    wrap(::PokeBattle_Scene, :pbCommandMenuEx, before: ->(s, i, *_) { Macros.prompt_enter(s, i) }, after: ->(_s) { Macros.prompt_leave })
    wrap(::PokeBattle_Scene, :pbCommandMenu, before: ->(s, i) { Macros.prompt_start(s, i) })
    wrap(::PokeBattle_Scene, :pbShowBattleStats, before: ->(_s) { block }, after: ->(_s) { unblock })
    wrap(::PokeBattle_Scene, :pbSwitch, before: ->(_s) { sub_enter }, after: ->(_s) { sub_leave },
         override: ->(s, i, *_) { Macros.switch_choice(s, i) })
    %i[pbItemMenu pbForgetMove pbChooseMove].each do |m|
      wrap(::PokeBattle_Scene, m, before: ->(_s) { block }, after: ->(_s) { unblock })
    end
    return unless defined?(::PokemonScreen_Scene)
    wrap(::PokemonScreen_Scene, :pbStartScene, after: ->(s) { sub_measure(s) })
    wrap(::PokemonScreen_Scene, :pbSummary, before: ->(_s) { block }, after: ->(_s) { unblock })
  end

  # Scene_Map.rb:43 updateSpritesets runs once a frame on the overworld (and after transfers, which rebuild the
  # spritesets). Game_SelfSwitches#[]= and Game_Event#erase are RPG Maker XP's own and mark the list stale.
  def self.install_map_hooks
    wrap(::Scene_Map, :updateSpritesets, after: ->(s) { map_frame(s) }) if defined?(::Scene_Map)
    wrap(::Game_SelfSwitches, :[]=, after: ->(_s) { items_changed }) if defined?(::Game_SelfSwitches)
    wrap(::Game_Event, :erase, after: ->(_s) { items_changed }) if defined?(::Game_Event)
  end
end

PokePalOverlay.install_hooks
