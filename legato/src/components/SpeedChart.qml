import QtQuick

// The per-second WPM curve from a finished run: a soft accent area under a
// crisp line, with a red tick on every second that carried an error.
Canvas {
    id: chart
    property var samples: []
    property var errors: []
    property color line: theme.accent
    property real pad: 10

    onSamplesChanged: requestPaint()
    onErrorsChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    Component.onCompleted: requestPaint()

    onPaint: {
        var ctx = getContext("2d");
        ctx.reset();
        var w = width, h = height;
        ctx.clearRect(0, 0, w, h);
        var n = samples ? samples.length : 0;

        // Baseline grid.
        ctx.strokeStyle = theme.borderSoft;
        ctx.lineWidth = 1;
        for (var g = 0; g <= 2; ++g) {
            var gy = pad + (h - 2 * pad) * g / 2 + 0.5;
            ctx.beginPath(); ctx.moveTo(pad, gy); ctx.lineTo(w - pad, gy); ctx.stroke();
        }
        if (n < 1) return;

        var maxV = 10;
        for (var i = 0; i < n; ++i) maxV = Math.max(maxV, samples[i]);
        maxV = Math.ceil(maxV / 10 + 0.4) * 10;

        var xAt = function (i) { return pad + (w - 2 * pad) * (n <= 1 ? 0.5 : i / (n - 1)); };
        var yAt = function (v) { return h - pad - (h - 2 * pad) * Math.min(v, maxV) / maxV; };

        // Area fill.
        var grad = ctx.createLinearGradient(0, pad, 0, h - pad);
        grad.addColorStop(0, Qt.rgba(line.r, line.g, line.b, 0.22));
        grad.addColorStop(1, Qt.rgba(line.r, line.g, line.b, 0.0));
        ctx.beginPath();
        ctx.moveTo(xAt(0), h - pad);
        for (i = 0; i < n; ++i) ctx.lineTo(xAt(i), yAt(samples[i]));
        ctx.lineTo(xAt(n - 1), h - pad);
        ctx.closePath();
        ctx.fillStyle = grad;
        ctx.fill();

        // The line.
        ctx.beginPath();
        for (i = 0; i < n; ++i) {
            var x = xAt(i), y = yAt(samples[i]);
            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
        }
        ctx.strokeStyle = line;
        ctx.lineWidth = 2;
        ctx.lineJoin = "round";
        ctx.lineCap = "round";
        ctx.stroke();

        // Error ticks.
        if (errors && errors.length) {
            ctx.fillStyle = theme.error;
            for (i = 0; i < errors.length && i < n; ++i) {
                if (errors[i] > 0) {
                    var ex = xAt(i);
                    ctx.beginPath();
                    ctx.arc(ex, yAt(samples[i]), 2.6, 0, Math.PI * 2);
                    ctx.fill();
                }
            }
        }
    }
}
