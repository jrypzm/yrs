import QtQuick

// Daily WPM over the last stretch of practice: a faint accuracy band, the WPM
// line, and a hollow marker on every day that set a personal best.
Canvas {
    id: chart
    property var points: []   // [{date, wpm, accuracy, best}]
    property color line: theme.accent
    property real pad: 14

    onPointsChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    Component.onCompleted: requestPaint()

    onPaint: {
        var ctx = getContext("2d");
        ctx.reset();
        var w = width, h = height;
        ctx.clearRect(0, 0, w, h);
        var n = points ? points.length : 0;

        ctx.strokeStyle = theme.borderSoft;
        ctx.lineWidth = 1;
        for (var g = 0; g <= 3; ++g) {
            var gy = pad + (h - 2 * pad) * g / 3 + 0.5;
            ctx.beginPath(); ctx.moveTo(pad, gy); ctx.lineTo(w - pad, gy); ctx.stroke();
        }

        if (n < 1) {
            ctx.fillStyle = theme.dim;
            ctx.font = "12px '" + theme.sans + "'";
            ctx.textAlign = "center";
            ctx.fillText("No runs yet — your trend appears here.", w / 2, h / 2);
            return;
        }

        var maxV = 20;
        for (var i = 0; i < n; ++i) maxV = Math.max(maxV, points[i].wpm, points[i].best);
        maxV = Math.ceil(maxV / 20 + 0.3) * 20;

        var xAt = function (i) { return pad + (w - 2 * pad) * (n <= 1 ? 0.5 : i / (n - 1)); };
        var yAt = function (v) { return h - pad - (h - 2 * pad) * Math.min(v, maxV) / maxV; };

        // Area under WPM.
        var grad = ctx.createLinearGradient(0, pad, 0, h - pad);
        grad.addColorStop(0, Qt.rgba(line.r, line.g, line.b, 0.18));
        grad.addColorStop(1, Qt.rgba(line.r, line.g, line.b, 0.0));
        ctx.beginPath();
        ctx.moveTo(xAt(0), h - pad);
        for (i = 0; i < n; ++i) ctx.lineTo(xAt(i), yAt(points[i].wpm));
        ctx.lineTo(xAt(n - 1), h - pad);
        ctx.closePath();
        ctx.fillStyle = grad;
        ctx.fill();

        // WPM line.
        ctx.beginPath();
        for (i = 0; i < n; ++i) {
            var x = xAt(i), y = yAt(points[i].wpm);
            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
        }
        ctx.strokeStyle = line;
        ctx.lineWidth = 2;
        ctx.lineJoin = "round";
        ctx.stroke();

        // PB markers.
        for (i = 0; i < n; ++i) {
            if (points[i].best >= points[i].wpm && points[i].best > 0) {
                var bx = xAt(i), by = yAt(points[i].best);
                ctx.beginPath();
                ctx.arc(bx, by, 3.2, 0, Math.PI * 2);
                ctx.fillStyle = theme.background;
                ctx.fill();
                ctx.lineWidth = 1.6;
                ctx.strokeStyle = line;
                ctx.stroke();
            }
        }
    }
}
