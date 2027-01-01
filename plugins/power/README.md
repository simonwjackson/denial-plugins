# Power

Tap or drag the gauge in quick settings to pick a level from 1 to 5. Hold
it to change the CPU and GPU ranges and see the current ceilings in MHz.
Restore defaults asks the service to release the limits.

Requires a Denial shell with `ShellQuickTileRange`, `ShellQuickTilePanel`
and `ShellStatusMark`, and `org.mountainous.Power1` on the system bus.
Where `org.nx809j.FanMode` is present, Silent follows the hardware switch.
Changing Power or restoring defaults does not change Silent.
