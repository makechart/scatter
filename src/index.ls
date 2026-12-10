#scale-pr = require './scale-pr'

get-label-force = (d3) ->
  # helpers -----------------------------------------------------
  clamp = (v, lo, hi) -> if v < lo then lo else if v > hi then hi else v
  nearest-on-rect = (cx, cy, d) ->
    hw = (d.w or 0) / 2
    hh = (d.h or 0) / 2
    left   = d.x - hw
    right  = d.x + hw
    top    = d.y - hh
    bottom = d.y + hh
    [ clamp(cx, left, right), clamp(cy, top, bottom) ]

  # === Custom force: 矩形環帶 + 矩形/圓碰撞 + X 對齊 + 內邊界限制 =========
  force-label-rect-band = (opts={}) ->
    # 目標圓心/半徑
    get-px = opts.get-px or ((d)-> d.data.px)
    get-py = opts.get-py or ((d)-> d.data.py)
    get-pr = opts.get-pr or ((d)-> d.data.radius)

    # 規格參數
    band-margin = opts.band-margin or 5
    rect-pad    = opts.rect-pad or 2
    circle-pad  = opts.circle-pad or 0
    k-band      = opts.k-band or 0.35
    k-collide   = opts.k-collide or 0.7
    it-rect     = opts.it-rect or 2
    it-circle   = opts.it-circle or 1
    k-alignx    = opts.k-alignx or 0.12
    align-dead  = opts.align-deadband or 1

    # ★ 畫布範圍（必填）＋ 邊界保留距（可選）
    canvas-w    = opts.canvas-w or 800
    canvas-h    = opts.canvas-h or 600
    bounds-pad  = opts.bounds-pad or 0      # 例如想距離邊緣保留 8px，就設 8
    k-bounds    = opts.k-bounds or 0.9      # 邊界推回力（建議偏強些）

    nodes = null
    circles = null

    resolve-circles = ->
      circles := (for d in nodes
        { x: +get-px(d), y: +get-py(d), r: +get-pr(d) })

    # 1) band：讓「資料點→矩形外殼最近點」距離 ≈ r + margin
    apply-band = (alpha) ->
      for d in nodes
        cx = +get-px d; cy = +get-py d; pr = +get-pr d
        target = pr + band-margin
        [px, py] = nearest-on-rect cx, cy, d
        dx = px - cx; dy = py - cy
        dist = Math.hypot dx, dy
        if dist is 0
          ps = [
            [Math.abs((d.x - d.w/2) - cx), d.x - d.w/2 - target, d.y],
            [Math.abs((d.x + d.w/2) - cx), d.x + d.w/2 + target, d.y],
            [Math.abs((d.y - d.h/2) - cy), d.x, d.y - d.h/2 - target],
            [Math.abs((d.y + d.h/2) - cy), d.x, d.y + d.h/2 + target]
          ]
          ps.sort (a,b) -> if a.0 < b.0 => -1 else if a.0 > b.0 => 1 else 0
          dx = ps.0.1 - cx
          dy = ps.0.2 - cy
          dist = Math.hypot dx, dy
        if dist <= target
          k = (target - dist) / dist * (k-band * alpha)
          d.vx = (d.vx or 0) + dx * k
          d.vy = (d.vy or 0) + dy * k
        else if dist > target
          k = (dist - target) / dist * (k-band * alpha)
          d.vx = (d.vx or 0) - dx * k
          d.vy = (d.vy or 0) - dy * k

    # 1.5) X 對齊（弱）：把 label 中心往 px 拉，僅作用於 vx
    apply-align-x = (alpha) ->
      return unless k-alignx > 0
      for d in nodes
        px = +get-px d
        dx = px - d.x
        if Math.abs(dx) > align-dead
          d.vx = (d.vx or 0) + dx * k-alignx * alpha

    # 2) 矩形-矩形碰撞（AABB，最小重疊軸）
    apply-rect-collide = (alpha) ->
      qt = d3.quadtree!.x((d)->d.x).y((d)->d.y).addAll nodes
      for d in nodes
        ahw = (d.w or 0)/2 + rect-pad
        ahh = (d.h or 0)/2 + rect-pad
        x0 = d.x - (ahw + 200); y0 = d.y - (ahh + 200)
        x1 = d.x + (ahw + 200); y1 = d.y + (ahh + 200)
        qt.visit (nd, nx0, ny0, nx1, ny1) ->
          q = nd.data
          if q? and q isnt d
            bhw = (q.w or 0)/2 + rect-pad
            bhh = (q.h or 0)/2 + rect-pad
            dx = q.x - d.x; dy = q.y - d.y
            if Math.abs(dx) < (ahw + bhw) and Math.abs(dy) < (ahh + bhh)
              ox = (ahw + bhw) - Math.abs(dx)
              oy = (ahh + bhh) - Math.abs(dy)
              if ox < oy
                sgn = if dx >= 0 then 1 else -1
                sep = ox * sgn; k = (k-collide * alpha) * 0.5
                d.vx = (d.vx or 0) - sep * k
                q.vx = (q.vx or 0) + sep * k
              else
                sgn = if dy >= 0 then 1 else -1
                sep = oy * sgn; k = (k-collide * alpha) * 0.5
                d.vy = (d.vy or 0) - sep * k
                q.vy = (q.vy or 0) + sep * k
          (nx0 > x1) or (nx1 < x0) or (ny0 > y1) or (ny1 < y0)

    # 3) 矩形-圓碰撞（label vs 所有資料點）
    apply-rect-circle = (alpha) ->
      qt = d3.quadtree!.x((c)->c.x).y((c)->c.y).addAll circles
      for d in nodes
        ahw = (d.w or 0)/2; ahh = (d.h or 0)/2
        x0 = d.x - (ahw + 300); y0 = d.y - (ahh + 300)
        x1 = d.x + (ahw + 300); y1 = d.y + (ahh + 300)
        qt.visit (nd, nx0, ny0, nx1, ny1) ->
          c = nd.data
          if c?
            [px, py] = nearest-on-rect c.x, c.y, d
            dx = px - c.x; dy = py - c.y
            dist = Math.hypot dx, dy
            need = c.r + circle-pad
            if dist < need
              if dist is 0
                dx = d.x - c.x; dy = d.y - c.y
                if dx is 0 and dy is 0
                  dx = (Math.random! - 0.5) * 1e-6
                  dy = (Math.random! - 0.5) * 1e-6
                dist = Math.hypot dx, dy
              sep = (need - dist); k = (k-collide * alpha)
              d.vx = (d.vx or 0) + (dx / dist) * sep * k
              d.vy = (d.vy or 0) + (dy / dist) * sep * k
          (nx0 > x1) or (nx1 < x0) or (ny0 > y1) or (ny1 < y0)

    # 4) ★ 邊界力：避免越界（以矩形外框 + bounds-pad 為準）
    apply-bounds = (alpha) ->
      lw = bounds-pad
      tw = bounds-pad
      rw = canvas-w - bounds-pad
      bw = canvas-h - bounds-pad
      for d in nodes
        hw = (d.w or 0) / 2
        hh = (d.h or 0) / 2
        # 左邊
        overL = (d.x - hw) - lw
        if overL < 0
          d.vx = (d.vx or 0) - overL * k-bounds * alpha
        # 右邊
        overR = (d.x + hw) - rw
        if overR > 0
          d.vx = (d.vx or 0) - overR * k-bounds * alpha
        # 上邊
        overT = (d.y - hh) - tw
        if overT < 0
          d.vy = (d.vy or 0) - overT * k-bounds * alpha
        # 下邊
        overB = (d.y + hh) - bw
        if overB > 0
          d.vy = (d.vy or 0) - overB * k-bounds * alpha

    force = (alpha) ->
      return unless nodes? and nodes.length
      apply-band alpha           # 半徑帶
      apply-align-x alpha        # X 置中（弱）
      for i from 0 til it-rect   # 矩形-矩形
        apply-rect-collide alpha
      for i from 0 til it-circle # 矩形-圓
        apply-rect-circle alpha
      apply-bounds alpha         # ★ 邊界推回
      return

    force.initialize = (_) ->
      nodes := _
      resolve-circles!
      return

    force.update-circles = ->
      resolve-circles!
      force

    force
  force-label-rect-band

module.exports =
  pkg:
    # lite: 不帶 d3 的 base. 補間改用 chart.anim, 可以逐格錄影 ( 見 @plotdb/chart utils/anim )
    extend: {name: "@makechart/base", version: "^0.2.2", path: "lite/index.html"}
    # 標籤排版用 d3-force / d3-quadtree ( 不需要 d3 core, 依相依順序載入 )
    dependencies: [
    * name: \d3-dispatch, version: "3.0.1", path: "dist/d3-dispatch.min.js", async: false
    * name: \d3-quadtree, version: "3.0.1", path: "dist/d3-quadtree.min.js", async: false
    * name: \d3-timer, version: "3.0.1", path: "dist/d3-timer.min.js", async: false
    * name: \d3-force, version: "3.0.0", path: "dist/d3-force.min.js", async: false
    ]
  init: ({root, context, t, pubsub}) ->
    pubsub.fire \init, mod: mod({context, t})

_corr = (data) ->
  [x,y] = [data.map((d) -> d.x), data.map((d) -> d.y)]
  if (n = x.length) <= 0 => return [0,0]
  sx = x.reduce(((a,b) -> a + b), 0)
  sy = y.reduce(((a,b) -> a + b), 0)
  sxq = x.reduce(((a,b) -> a + b * b), 0)
  syq = y.reduce(((a,b) -> a + b * b), 0)
  sp = [(x[i] * y[i]) for i from 0 til n].reduce(((a,b) -> a + b), 0)
  num = sp - (sx * sy / n)
  den = sxq - (sx * sx / n)
  if !den => return [0,0]
  return [
    ((sy * sxq / n) - (sx * sp / n)) / den,
    num / den
  ]

mod = ({context, t}) ->
  {chart,d3,debounce} = context
  {scale: Scale, shape, anim: {join}} = chart.utils
  svgns = "http://www.w3.org/2000/svg"
  mk = (p, tag) -> p.appendChild document.createElementNS(svgns, tag)
  attrs = (n, o) -> for k, v of o => n.setAttribute k, v
  # 同 d3.extent: 略過 null / NaN
  extent = (list) ->
    vs = list.filter -> it? and it >= it
    if vs.length => [Math.min.apply(Math, vs), Math.max.apply(Math, vs)] else [undefined, undefined]
  sample: ->
    raw: [0 to 300].map (v) ~>
      type = Math.floor(Math.random! * 5)
      args = [
        [0 100 0 100 3 3]
        [50 50 50 50 7 2]
        [30 20 60 40 2 3]
        [80 20 30 30 2 2]
        [30 10 30 10 3 4]
      ]
      p =
        x: Math.round(Math.random! * args[type].0 + args[type].1)
        y: Math.round(Math.random! * args[type].2 + args[type].3)
        s: Math.round(Math.random! * args[type].4 + args[type].5)
      p <<<
        name: "Node #v"
        c: <[Apple Banana Peach Melon Orange]>[type]
        o: v

    binding:
      x: {key: \x, unit: 'KM'}
      y: {key: \y, unit: 'KG'}
      size: {key: \s, unit: 'Days'}
      cat: {key: \c}
      name: {key: \name}
      order: {key: \o}
  # 樣式預設集: 網站先把設定重設成預設值, 再深度合併 config. 所以只寫跟預設不同的部分
  styles:
    * id: \default, name: {en: "Default", "zh-TW": "預設"}, config: {}
    # 兩軸格線, 有格線就不要刻度線; 不畫迴歸線
    * id: \grid, name: {en: "Grid", "zh-TW": "格線"}
      config:
        xaxis: {grid: {enabled: true}, tick: {inner: 0}}
        yaxis: {grid: {enabled: true}, tick: {inner: 0}}
        regression: {enabled: false}
    # 半透明、沒有外框的大點, 重疊處自然變深
    * id: \soft, name: {en: "Soft", "zh-TW": "柔和"}
      config:
        dot: {opacity: 0.45, stroke-width: 0, max-radius: 9}
        regression: {enabled: false}
    # 大的實心點加白邊, 重疊處留一道白縫, 點多時也分得開
    * id: \outline, name: {en: "White outline", "zh-TW": "白邊"}
      config:
        dot: {opacity: 0.95, stroke: \#ffffff, stroke-width: 2, min-radius: 2, max-radius: 11}
        xaxis: {grid: {enabled: true}, tick: {inner: 0}, baseline: {show: false}}
        yaxis: {grid: {enabled: true}, tick: {inner: 0}, baseline: {show: false}}
    # 極簡: 沒有軸線、刻度、軸標題與迴歸線, 圖例在下
    * id: \minimal, name: {en: "Minimal", "zh-TW": "極簡"}
      config:
        dot: {opacity: 0.8, stroke-width: 0}
        xaxis: {baseline: {show: false}, tick: {inner: 0}, caption: {show: false}}
        yaxis: {baseline: {show: false}, tick: {inner: 0}, caption: {show: false}}
        regression: {enabled: false}
        legend: {position: \bottom, actions: false}
  config: {
    legend: {} <<< chart.utils.config.preset.legend
    tip: {} <<< chart.utils.config.preset.tip
    xaxis: JSON.parse(JSON.stringify(chart.utils.config.preset.axis)) <<< do
      scale:
        type: \choice, defalut: \linear
        desc: {en: "how values map to positions: linear; pr spreads the dots by percentile rank; log uses a symmetric log scale ( works with 0 and negatives )", "zh-TW": "數值對應到位置的方式：linear 線性；pr 依百分位排名平均攤開；log 對稱對數刻度 ( 可處理 0 與負數 )"}
        values: [
        * name: \Linear, value: \linear
        * name: 'Percentile Rank', value: \pr
        * name: 'Log Scale', value: \log
        ]
      grid:
        enabled: type: \boolean, default: false
        color: type: \color, default: 'rgba(0,0,0,0.1)'
        stroke-width: type: \number, default: 1, min: 0, max: 10, step: 0.5
        stroke-dasharray: type: \text, default: ''
    yaxis: JSON.parse(JSON.stringify(chart.utils.config.preset.axis)) <<< do
      scale:
        type: \choice, defalut: \linear
        desc: {en: "how values map to positions: linear; pr spreads the dots by percentile rank; log uses a symmetric log scale ( works with 0 and negatives )", "zh-TW": "數值對應到位置的方式：linear 線性；pr 依百分位排名平均攤開；log 對稱對數刻度 ( 可處理 0 與負數 )"}
        values: [
        * name: \Linear, value: \linear
        * name: \PR, value: \pr
        * name: 'Log Scale', value: \log
        ]
      grid:
        enabled: type: \boolean, default: false
        color: type: \color, default: 'rgba(0,0,0,0.1)'
        stroke-width: type: \number, default: 1, min: 0, max: 10, step: 0.5
        stroke-dasharray: type: \text, default: ''
  } <<< chart.utils.config.preset.default <<< do
    alignRange:
      name: "align data range", type: \boolean, default: false, desc: {en: "give the x and y axes the same value range, so both axes read on one scale", "zh-TW": "X 軸與 Y 軸使用同一個數值範圍，兩軸的刻度可以直接比較"}
    dot:
      min-radius: name: "min radius", type: \number, default: 1, min: 0.0, max: 100, step: 0.1, desc: {en: "radius of the dot with the smallest size value, relative to the plot width ( 100 = a fifth of the width )", "zh-TW": "size 最小的點的半徑，以繪圖區寬度為基準 ( 100 = 寬度的五分之一 )"}
      max-radius: name: "max radius", type: \number, default: 6, min: 0.1, max: 100, step: 0.1, desc: {en: "radius of the dot with the largest size value, relative to the plot width ( 100 = a fifth of the width ); without a size field, every dot is half this value in px", "zh-TW": "size 最大的點的半徑，以繪圖區寬度為基準 ( 100 = 寬度的五分之一 )；沒有綁定 size 時，每個點的半徑是這個值的一半 ( px )"}
      opacity: type: \number, default: 0.75, min: 0, max: 1, step: 0.01, desc: {en: "opacity of the dots ( 0 to 1 ); dimmed dots use half of it", "zh-TW": "點的不透明度 ( 0 到 1 )；淡化的點用這個值的一半"}
      stroke: type: \color, default: \#000, desc: {en: "outline color of the dots", "zh-TW": "點的外框顏色"}
      stroke-width: type: \number, default: 1, min: 0, max: 100, step: 0.5, desc: {en: "outline width of the dots ( px )", "zh-TW": "點的外框粗細 ( px )"}
    # the result of force-label-rect-band isn't good enough, sometimes labels just overlap with nodes.
    # so we show consider hiding this option.
    label:
      enabled: type: \boolean, default: false, desc: {en: "show a text label at each dot ( the label field, or the name ); labels are pushed apart by a force layout and may still overlap dots", "zh-TW": "在每個點旁顯示文字標籤 ( label 欄位，沒有時用 name )；標籤以力導向排開，仍可能壓到點"}
      font: {} <<< chart.utils.config.preset.font
      cap:
        type: \quantity, default: \100p
        desc: {en: "limit how many labels are shown: a percentage of all dots ( ﹪ ) or a fixed count ( pts )", "zh-TW": "限制顯示幾個標籤：全部點數的百分比 ( ﹪ ) 或固定數量 ( pts )"}
        units:
          * name: \﹪, max: 100, min: 0, step: 1, default: 10
          * name: \pts, step: 1, default: 100

    trend:
      enabled: type: \boolean, default: false, desc: {en: "connect the dots with a line in the order of the order field; dashes move along the line", "zh-TW": "依 order 欄位的順序把點連成一條線；虛線會沿著線流動"}
      stroke: type: \color, default: 'rgba(0,0,0,.3)', desc: {en: "color of the trend line", "zh-TW": "趨勢線的顏色"}
      stroke-width: type: \number, default: 1, min: 0, max: 100, step: 0.5, desc: {en: "width of the trend line ( px )", "zh-TW": "趨勢線的粗細 ( px )"}
      stroke-dasharray: type: \text, default: '5 5', desc: {en: "dash pattern, e.g. 5 5; empty for a solid line", "zh-TW": "虛線樣式，例如 5 5；空白為實線"}
      opacity: type: \number, default: 0.5, min: 0, max: 1, step: 0.01
      mode: type: \choice, values: <[curve linear]>, default: \linear, desc: {en: "curve draws a smooth line through the dots, linear uses straight segments", "zh-TW": "curve 以平滑曲線穿過各點，linear 用直線連接"}
      cap: type: \choice, values: <[butt round square]>, default: \round, desc: {en: "shape of the line ends", "zh-TW": "線段端點的形狀"}
      join: type: \choice, values: <[bevel miter round]>, default: \round, desc: {en: "shape of the corners where segments meet", "zh-TW": "線段轉折處的形狀"}
    regression:
      enabled: type: \boolean, default: true, desc: {en: "draw the least-squares regression line of the visible dots", "zh-TW": "畫出可見資料點的最小平方法迴歸線"}
      stroke: type: \color, default: \#000, desc: {en: "color of the regression line", "zh-TW": "迴歸線的顏色"}
      stroke-width: type: \number, default: 1, min: 0, max: 100, step: 0.5, desc: {en: "width of the regression line ( px )", "zh-TW": "迴歸線的粗細 ( px )"}
      stroke-dasharray: type: \text, default: '5 5', desc: {en: "dash pattern, e.g. 5 5; empty for a solid line", "zh-TW": "虛線樣式，例如 5 5；空白為實線"}
      opacity: type: \number, default: 0.5, min: 0, max: 1, step: 0.01, desc: {en: "opacity of the regression line ( 0 to 1 )", "zh-TW": "迴歸線的不透明度 ( 0 到 1 )"}
  # 段落 ( tab ) 的說明, key 是段落的路徑. preset 的段落由 chart.utils.config.tabinfo 掛上來, 共用的 common 由核心補.
  # label 是點旁的文字標籤, 不是 preset 的 label
  tabinfo: chart.utils.config.tabinfo({xaxis: \axis, yaxis: \axis, legend: \legend, tip: \tip}) <<<
    dot: desc: {en: "size, opacity and outline of the dots", "zh-TW": "點的大小、不透明度與外框"}
    label: desc: {en: "text labels next to the dots", "zh-TW": "點旁的文字標籤"}
    trend: desc: {en: "a line connecting the dots in the order of the order field", "zh-TW": "依 order 欄位的順序把點連起來的線"}
    regression: desc: {en: "the least-squares regression line of the visible dots", "zh-TW": "可見資料點的最小平方法迴歸線"}
  dimension:
    name: {type: \NC, name: "name"}
    label: {type: \N, name: "label", desc: "text dedicated for showing in label. name will be used if omitted"}
    cat: {type: \C, name: "category"}
    size: {type: \R, name: "size"}
    x: {type: \R, name: "X coordinate"}
    y: {type: \R, name: "Y coordinate"}
    order: {type: \O, name: "Order"}
  init: ->
    @focus-mode = enabled: false, names: []
    @on \focus, (o = {}) ~>
      @focus-mode.names = names = (if Array.isArray(o.names) => o.names else [o.names]).filter -> it
      @focus-mode.enabled = !!names.length
      if @parsed => @render!
    @dimed = (d) ~>
      !((!@has.cat or @legend.is-selected d.cat) and !(@focus-mode.enabled and !d.focused))
    @label-force = get-label-force d3
    @tint = tint = new chart.utils.tint!
    @sim = d3.forceSimulation!
    @sim.stop!
    @g = Object.fromEntries <[view xaxis yaxis legend]>.map ~> [it, @layout.get-group it]
    @grid-x = mk @g.view, \g
      ..setAttribute \class, \grid-x
    @grid-y = mk @g.view, \g
      ..setAttribute \class, \grid-y
    @regression = mk @g.view, \line
    attrs @regression, {opacity: 0, class: \regression}
    @trend = mk @g.view, \path
    attrs @trend, {opacity: 0, class: \trend}
    @trend-ani = mk @trend, \animate
    attrs @trend-ani, attributeName: \stroke-dashoffset, repeatCount: \indefinite, dur: \1s, values: "0;1", times: "0;1"
    @scale = scale = {}
    @yaxis = new chart.utils.axis layout: @layout, name: \yaxis, direction: \left
    @xaxis = new chart.utils.axis layout: @layout, name: \xaxis, direction: \bottom
    @line = shape.line!
      .defined (d) ~> !(isNaN(d.y) or isNaN(d.x))
      .x (d) ~> @scale.x d.x
      .y (d) ~> @scale.y d.y
    @legend = new chart.utils.legend do
      layout: @layout
      name: \legend
      root: @root
      shape: (d) -> @setAttribute \fill, tint.get d.key
    @legend.on \select, ~> @bind!; @resize!; @render!
    @tip = new chart.utils.tip {
      root: @root
      accessor: ({evt}) ~>
        format = chart.utils.format.from @cfg.tip.format or \.3s
        if !(evt.target and data = evt.target.__data__) => return null
        v = if isNaN(data.size) => '-'
        else "#{format data.size}#{((@binding or {}).size or {}).unit or ''}"
        return do
          name: [
            if data.cat? => "#{data.cat} / " else ''
            (data.name or '')
            if data.order => " / #{data.order}" else ''
          ].join('')
          value: if @has.size => v else '-'
      range: ~> @layout.get-node \view .getBoundingClientRect!
    }
  destroy: -> if @tip => @tip.destroy!
  parse: ->
    # 換資料後舊類別不再佔著色號 ( 配色在 resize 裡依資料順序分配 )
    @tint.reset!
    # 綁了但欄位不存在 ( 例如 host 把沒用到的維度綁到空欄位 ) 當作沒綁, 不然 legend 會出現 undefined 一項
    @has = {}
    for k in <[cat size label]> => @has[k] = !!@binding[k] and @data.some(-> it[k]?)
    @parsed = @data.map (d) ->
      ret = {} <<< d
      ret.size = if isNaN(d.size) => 0 else d.size
      ret.x = ret._raw_x = if isNaN(d.x) => 0 else d.x
      ret.y = ret._raw_y = if isNaN(d.y) => 0 else d.y
      ret
    @parsed.sort (a,b) -> if a.size < b.size => -1 else if a.size > b.size => 1 else 0
    @xlist = @parsed.map (d) -> d.x
    @ylist = @parsed.map (d) -> d.y
    @xlist.sort (a,b) -> if a < b => -1 else if a > b => 1 else 0
    @ylist.sort (a,b) -> if a < b => -1 else if a > b => 1 else 0

  resize: ->
    @parsed.map (d) -> d <<< x: d._raw_x, y: d._raw_y
    ret = /(\d+)(\D+)/.exec((@cfg.label or {}).cap)
    if ret =>
      len = +ret.1
      if ret.2 == \﹪ => len = Math.round(len * @parsed.length / 100)
    else len = @parsed.length
    @parsed.map (d,i) -> d.label-capped = i > len
    @nodes = @parsed.map (data) ->
      ret = {data}
      data.node = ret
      ret

    @tint.set @cfg.palette
    @tip.toggle(if @cfg.{}tip.enabled? => @cfg.tip.enabled else true)
    @line.curve if @cfg.trend.mode == \curve => shape.curve.catmull-rom else shape.curve.linear
    @root.querySelector('.pdl-layout').classList.toggle \legend-bottom, @cfg.legend.position == \bottom
    @root.querySelector('.pdl-layout').classList.toggle \xaxis-center, @cfg.xaxis.center == true
    @root.querySelector('.pdl-layout').classList.toggle \yaxis-center, @cfg.yaxis.center == true
    @legend.config @cfg.legend
    # 配色依類別在資料裡出現的順序先分好 ( 圖例照 parsed, 是依大小排過的 ), 不讓圖例先拿.
    # 上面已 set 整個色盤, tag 指定的類別先佔好它的顏色. key 跟點一致 ( 沒有類別的用 '' )
    if @has.cat => Array.from(new Set(@data.map -> it.cat)).map ~> @tint.get(if it? => it else '')
    ticks = if !@has.cat => []
    else Array.from(new Set(@parsed.map -> it.cat)).map -> {key: it, text: it}
    @legend.data ticks
    @layout.update false
    ext =
      y: extent @parsed.map(-> it.y)
      x: extent @parsed.map(-> it.x)
      s: extent @parsed.map(-> it.size)
    if @cfg.align-range =>
      ext.y = ext.x = [Math.min.apply(Math, ext.y ++ ext.x), Math.max.apply(Math, ext.y ++ ext.x)]
    axising = ~>
      @layout.update false
      box = @layout.get-box \view
      maxr = (@cfg.dot.max-radius or 6) * box.width * 0.2 / 100
      minr = (@cfg.dot.min-radius or 0) * box.width * 0.2 / 100
      pad = maxr + @cfg.dot.stroke-width

      @scale.s = Scale.sqrt!domain(ext.s).range [minr, maxr]
      @scale.y = switch @cfg.yaxis.scale
        | \log => Scale.symlog!domain(ext.y).range [box.height - pad, pad]
        | \pr => scale-pr {clamp: true} .domain(@ylist).range [box.height - pad, pad]
        | _ => Scale.linear!domain(ext.y).range [box.height - pad, pad]
      max-tick = Math.ceil(@layout.get-box \yaxis .height / 16) >? 2
      yticks = @scale.y.ticks((@cfg.{}xaxis.tick.count or 4) <? max-tick)
      ybind = (@binding.y or {})
      @yaxis.config @cfg.yaxis
      @yaxis.ticks yticks
      @yaxis.scale @scale.y
      ycap = (@cfg.yaxis.caption.text or ybind.name or ybind.key or '')
      if ybind.unit => ycap += "(#{ybind.unit})"
      @yaxis.caption ycap
      @yaxis.render!

      # Y-axis grid (horizontal lines)
      grid = (@cfg.yaxis.grid or {})
      gj = join root: @grid-y, tag: \line, data: (if grid.enabled => yticks else [])
      gj.exit.map -> it.remove!
      gj.nodes.map (n) ~>
        d = n.__data__
        attrs n, do
          x1: 0, x2: box.width, y1: @scale.y(d), y2: @scale.y(d)
          stroke: grid.color or 'rgba(0,0,0,0.1)'
          "stroke-width": grid.strokeWidth or 1
          "stroke-dasharray": grid.strokeDasharray or ''

      @scale.x = switch @cfg.xaxis.scale
        | \log => Scale.symlog!domain(ext.x).range [pad, box.width - pad]
        | \pr => scale-pr {clamp: true} .domain(@xlist).range [pad, box.width - pad]
        | _ => Scale.linear!domain(ext.x).range [pad, box.width - pad]
      max-tick = Math.ceil(@layout.get-box \xaxis .width / 80) >? 2
      xticks = @scale.x.ticks((@cfg.{}xaxis.tick.count or 4) <? max-tick)
      xbind = (@binding.x or {})
      @xaxis.config @cfg.xaxis
      @xaxis.ticks xticks
      @xaxis.scale @scale.x
      xcap = (@cfg.xaxis.caption.text or xbind.name or xbind.key or '')
      if xbind.unit => xcap += "(#{xbind.unit})"
      @xaxis.caption xcap
      @xaxis.render!

      # X-axis grid (vertical lines)
      grid = (@cfg.xaxis.grid or {})
      gj = join root: @grid-x, tag: \line, data: (if grid.enabled => xticks else [])
      gj.exit.map -> it.remove!
      gj.nodes.map (n) ~>
        d = n.__data__
        attrs n, do
          x1: @scale.x(d), x2: @scale.x(d), y1: 0, y2: box.height
          stroke: grid.color or 'rgba(0,0,0,0.1)'
          "stroke-width": grid.strokeWidth or 1
          "stroke-dasharray": grid.strokeDasharray or ''

    for i from 0 til 2 => axising!
    @parsed.map (d) ~>
      d.radius = if @has.size => @scale.s(d.size) >? 1 else (@cfg.dot.max-radius / 2) >? 1
      d.px = @scale.x d.x
      d.py = @scale.y d.y

    @nodes.map (n) -> n <<< {x: n.data.px, y: n.data.py}
    @sim.nodes @nodes

    box = @layout.get-box \view
    # the result of force-label-rect-band isn't good enough, sometimes labels just overlap with nodes.
    # so we by default hide this option.
    if (@cfg.label or {}).enabled =>
      @sim
        .force \label, @label-force do
          band-margin: 2 + @cfg.dot.stroke-width
          rect-pad: 4      # 文字框留白
          circle-pad: 2     # 文字框對圓的額外留白
          k-band: 1
          k-collide: 1.0
          it-rect: 2
          it-circle: 1
          k-alignx: 0.1      # ★ X 置中力（可依視覺調強弱）
          align-deadband: 1
          canvas-w: box.width
          canvas-h: box.height
          bounds-pad: 4        # 邊緣 padding
          k-bounds: 0.9        # 邊界力
      @sim
        .alpha 1
        .alphaDecay 0.01
        .velocityDecay 0.3
      # 不用 d3-timer 自己跑: 由 tick 每格推一步, 跟著 chart.anim 的時鐘走 ( 錄影時才拍得到 )
      @sim.stop!


  render: ->
    {data, line, binding, scale, tint, legend, cfg, parsed} = @
    @parsed.map (d) ~>
      d.focused = if !@focus-mode.names.length => true else ( d.name in @focus-mode.names )
    tween = (n, a, opt = {}) ~> @anim.tween n, a, {duration: 350} <<< opt
    cj = join root: @g.view, tag: \circle, cls: \data, data: @parsed
    cj.exit.map ~>
      @anim.interrupt it
      it.remove!
    cj.enter.map (n) ->
      d = n.__data__
      attrs n, do
        r: 0, cx: scale.x(d.x), cy: scale.y(d.y)
        fill: tint.get(if d.cat? => d.cat else '')
        stroke: cfg.dot.stroke, strokeWidth: cfg.dot.strokeWidth
    cj.nodes.map (n) ~>
      d = n.__data__
      tween n, do
        r: d.radius
        cx: scale.x d.x
        cy: scale.y d.y
        fill: tint.get(if d.cat? => d.cat else '')
        opacity: if @dimed(d) => 0.1 <? (cfg.dot.opacity / 2) else cfg.dot.opacity >? 0.1
        stroke: cfg.dot.stroke
        "stroke-width": cfg.dot.strokeWidth

    lj = join root: @g.view, tag: \text, cls: \label, data: (if (@cfg.label or {}).enabled => @parsed else [])
    lj.exit.map ~>
      @anim.interrupt it
      it.remove!
    lj.enter.map (n) ->
      d = n.__data__
      family = ((cfg.label or {}).font or {}).family
      attrs n, do
        class: "label #{if family => that.className or '' else ''}"
        "dominant-baseline": \middle
        "text-anchor": \middle
        transform: "translate(#{d.px},#{d.py})"
        "font-size": 0
      n.style.opacity = 0
    lj.nodes.map (n) ~>
      d = n.__data__
      n.setAttribute \font-size, (((cfg.label or {}).font or {}).size or \.75em)
      n.style.pointerEvents = if d.label-capped => \none else ''
      n.textContent = if @has.label => (d.label or '') else (d.name or '')
      box = n.getBBox!
      d.node.w = box.width
      d.node.h = box.height
    lj.nodes.map (n) ~>
      d = n.__data__
      tween n, {"style:opacity": if @dimed(d) or d.label-capped => 0 else 1}

    corr = _corr @parsed.filter (d,i) ~> !@has.cat or legend.is-selected(d.cat)

    [x1, x2] = scale.x.domain!
    [y1, y2] = [x1,x2].map -> it * corr.1 + corr.0
    if y1 < scale.y.domain!0 =>
      y1 = scale.y.domain!0
      x1 = (y1 - corr.0) / (corr.1 or 1)
    if y2 > scale.y.domain!1 =>
      y2 = scale.y.domain!1
      x2 = (y2 - corr.0) / (corr.1 or 1)
    [x1, x2, y1, y2] = [scale.x(x1), scale.x(x2), scale.y(y1), scale.y(y2)]
    hide-line = (isNaN(x1) or isNaN(x2) or isNaN(y1) or isNaN(y2)) or !(corr.0 or corr.1) or !cfg.regression.enabled

    tween @regression, do
      x1: if hide-line => 0 else x1
      x2: if hide-line => 0 else x2
      y1: if hide-line => 0 else y1
      y2: if hide-line => 0 else y2
      opacity: if hide-line => 0 else cfg.regression.opacity
      stroke: cfg.regression.stroke
      "stroke-width": cfg.regression.strokeWidth
      "stroke-dasharray": cfg.regression.strokeDasharray

    sorted = parsed.map(-> it{x,y,order})
    sorted.sort (a,b) -> if a.order < b.order => -1 else if a.o > b.o => 1 else 0
    attrs @trend, do
      d: line sorted
      fill: \none
      opacity: if cfg.trend.enabled => 1 else 0
      stroke: cfg.trend.stroke
      "stroke-width": cfg.trend.strokeWidth
      "stroke-dasharray": cfg.trend.strokeDasharray
      "stroke-linecap": cfg.trend.cap
      "stroke-linejoin": cfg.trend.join
    dashoffset = cfg.trend.strokeDasharray.split(' ').filter(->it?).reduce(((a,b)->a + +b),0)
    @trend-ani.setAttribute \values, "#dashoffset;0"

    @legend.render!
    @yaxis.render!
    @xaxis.render!
    if (@cfg.label or {}).enabled => @start!

  tick: ->
    {data, line, binding, scale, tint, legend, cfg} = @
    if !(@cfg.label or {}).enabled => return
    @_tick = (@_tick or 0) + 1
    if @sim.alpha! >= @sim.alpha-min! => @sim.tick!
    Array.from(@g.view.querySelectorAll ':scope > text.label').map (n) ->
      d = n.__data__
      n.setAttribute \transform, "translate(#{d.node.x},#{d.node.y})"
