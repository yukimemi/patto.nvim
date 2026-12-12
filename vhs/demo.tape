Output demo.gif
Set Shell "bash"
Set FontFamily "DejaVu Sans Mono"
Set FontSize 20
Set Width 1000
Set Height 440
Set Padding 20
Set Theme "Catppuccin Mocha"

Hide
Type "nvim -u /repo/vhs/init.lua -i NONE -n"
Enter
Wait+Screen /trail\.md.*3:1/
Show
Sleep 1200ms

Type "s"
Wait+Screen /aiver/
Sleep 1600ms
Type "a"
Wait+Screen /trail\.md.*4:1/
Sleep 1100ms

Space
Type "s"
Wait+Screen /sast/
Sleep 1800ms
Type "s"
Wait+Screen /bearings\.md.*4:1/
Sleep 1100ms

Type "So"
Wait+Screen /Narth/
Sleep 1600ms
Type "a"
Wait+Screen /bearings\.md.*3:2/
Sleep 1600ms

Hide
Type ":DemoFinish"
Enter
Type ":qa!"
Enter
