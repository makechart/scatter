# Change Logs

## v0.0.10

 - fix bug: without palette tags, the 5 position bands got interpolated colors that changed with the number of items, because names had taken the palette colors first. the bands now use the first 5 palette colors; with tags, colors are assigned to names in order on every draw ( also when only the palette changes ). refresh the lock ( @plotdb/chart 3.19.0: names skip colors reserved by tags ). palette tags still decide the colors of the tagged items. snapshots updated


## v0.0.9

 - specify the `@makechart/base` version in `extend` ( `^0.2.2` ), instead of always loading the latest base ( main )


## v0.0.8

 - legend at the bottom: the y axis column fits its tick labels ( `fit-content` as with the legend on the right ). it was a
   fixed 2em, so long tick labels ( e.g. 4,000,000 ) ran over the plot
 - add test case `legend:bottom,big-y` ( the y axis doesn't overlap the plot )


## v0.0.7

 - add `tabinfo`: descriptions ( en / zh-TW ) of the config sections, shown on the section tabs in the makechart style panel ( needs @plotdb/chart >= 3.17.0 )


## v0.0.6

 - add `desc` ( en / zh-TW ) to the config items, shown under the label in the makechart style panel


## v0.0.5

 - fix bug: `cat` / `size` / `label` bound to a field that doesn't exist in the data ( e.g. a host binding
   unused dimensions to an empty field ) were treated as bound. the legend showed one `undefined` item and
   dots were drawn at the minimum radius. they are now treated as unbound
 - add `unbound` test case


## v0.0.4

 - extend the lite base ( `@makechart/base` `lite/index.html`, no d3 ): needs `@makechart/base` >= 0.2.0
   and `@plotdb/chart` >= 3.7.0. scales / shapes / transitions use `chart.utils`, and transitions run on
   `chart.anim`, so animation can be recorded frame by frame ( `anim.manual` / `step` )
 - `d3-force` / `d3-quadtree` ( with `d3-dispatch`, `d3-timer` ) are loaded as dependencies for label layout.
   the label simulation advances one step per frame in `mod.tick` instead of running on its own timer
 - fix bug: grid `stroke-width` / `stroke-dasharray` were never applied
 - add test cases ( `test/index.ls`, run with `npm test` via `@makechart/viewer` )


## v0.0.3

 - support tie method in scale-pr


## v0.0.2

 - support centered axes
 - support dynamic labels
 - support label configurations
 - add label dimension for showing customized text in label
 - add `minRadius` option
 - support data range conversion (including Linear Scale, Percentile Rank and Log Scale)
 - use `charts.utils.format` instead of `d3.format`
 - fix trend line rendering issue
 - add `align-range` config, which makes x-axis and y-axis use the same value range.
 - add grid lines


## v0.0.1

init release
