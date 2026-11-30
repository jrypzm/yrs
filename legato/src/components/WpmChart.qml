import QtQuick

Item {
    id: chart
    property var samples: []
    property color lineColor: theme.accent
    property color gridColor: theme.border
    property int minimumMax: 40

    function css(color, alpha) {
        return "rgba(" + Math.round(color.r * 255) + "," + Math.round(color.g * 255) + ","
                + Math.round(color.b * 255) + "," + alpha + ")";
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative

        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            var data = [];
            for (var i = 0; i < chart.samples.length; ++i) {
                var value = Number(chart.samples[i]);
                if (isFinite(value))
                    data.push(value);
            }
            if (data.length < 2)
                return;

            var padX = 6, padY = 10;
            var usableW = width - padX * 2;
            var usableH = height - padY * 2;
            var maxValue = chart.minimumMax;
            for (var j = 0; j < data.length; ++j)
                maxValue = Math.max(maxValue, data[j]);
            maxValue *= 1.12;

            // Quiet grid so the shape reads before the numbers do.
            ctx.strokeStyle = chart.css(chart.gridColor, 0.9);
            ctx.lineWidth = 1;
            for (var g = 1; g <= 3; ++g) {
                var gy = padY + usableH * g / 4;
                ctx.beginPath();
                ctx.moveTo(padX, gy);
                ctx.lineTo(width - padX, gy);
                ctx.stroke();
            }

            var points = [];
            for (var k = 0; k < data.length; ++k) {
                var px = padX + usableW * k / (data.length - 1);
                var py = padY + usableH - (data[k] / maxValue) * usableH;
                points.push([px, py]);
            }

            var gradient = ctx.createLinearGradient(0, padY, 0, height - padY);
            gradient.addColorStop(0, chart.css(chart.lineColor, 0.22));
            gradient.addColorStop(1, chart.css(chart.lineColor, 0.0));
            ctx.fillStyle = gradient;
            ctx.beginPath();
            ctx.moveTo(points[0][0], height - padY);
            for (var p = 0; p < points.length; ++p)
                ctx.lineTo(points[p][0], points[p][1]);
            ctx.lineTo(points[points.length - 1][0], height - padY);
            ctx.closePath();
            ctx.fill();

            ctx.strokeStyle = chart.css(chart.lineColor, 0.95);
            ctx.lineWidth = 2;
            ctx.lineJoin = "round";
            ctx.beginPath();
            ctx.moveTo(points[0][0], points[0][1]);
            for (var q = 1; q < points.length; ++q)
                ctx.lineTo(points[q][0], points[q][1]);
            ctx.stroke();

            var last = points[points.length - 1];
            ctx.fillStyle = chart.css(chart.lineColor, 1.0);
            ctx.beginPath();
            ctx.arc(last[0], last[1], 3, 0, Math.PI * 2);
            ctx.fill();
        }
    }

    onSamplesChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()
    Component.onCompleted: canvas.requestPaint()
}
