import WidgetPacket
import CpuMonitor

def loop(widget: WidgetPacket.Widget, frameCount: int): int {
    calculateCpuUsage()

    widget.Draw.send(widget.Draw.ColorRect(
        WidgetPacket.Rect(0, 0, 220, 63),
        WidgetPacket.Color(0, 0, 0, 255),
        1
    ))

    let off = 200 / cpuUsagesCount;

    for i in 0->cpuUsagesCount - 1 { # -1 to prevent overflow
        let height = cpuUsages[i] / 100.0 * 20;
        let nextHeight = cpuUsages[i + 1] / 100.0 * 20;
        widget.Draw.send(widget.Draw.Line(
            10 + i * off,
            10 + (20 - height),
            10 + (i + 1) * off,
            10 + (20 - nextHeight),
            2,
            WidgetPacket.Color(255, 0, 0, 255)
        ))
    }

    widget.Draw.send(widget.Draw.Text(
        10,
        40,
        fmt("{}%", cpuUsage),
        WidgetPacket.Color(255, 255, 255, 255)
    ))
    return 0
}

let widget = WidgetPacket.Widget()
widget.start(loop)
