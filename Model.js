.pragma library

var PRESETS = [
  {
    name: "Flat",
    bands: [
      { type: "bq_lowshelf", freq: 80, q: 0.71, gain: 0.0 },
      { type: "bq_peaking", freq: 160, q: 1.20, gain: 0.0 },
      { type: "bq_peaking", freq: 400, q: 1.40, gain: 0.0 },
      { type: "bq_peaking", freq: 1000, q: 1.40, gain: 0.0 },
      { type: "bq_peaking", freq: 2500, q: 1.60, gain: 0.0 },
      { type: "bq_peaking", freq: 4500, q: 1.80, gain: 0.0 },
      { type: "bq_peaking", freq: 8000, q: 2.00, gain: 0.0 },
      { type: "bq_highshelf", freq: 12000, q: 0.71, gain: 0.0 }
    ]
  },
  {
    name: "Harman IE",
    bands: [
      { type: "bq_lowshelf", freq: 105, q: 0.71, gain: 4.5 },
      { type: "bq_peaking", freq: 200, q: 1.10, gain: -1.5 },
      { type: "bq_peaking", freq: 450, q: 1.30, gain: -0.5 },
      { type: "bq_peaking", freq: 1200, q: 1.40, gain: 0.5 },
      { type: "bq_peaking", freq: 3000, q: 1.50, gain: 3.5 },
      { type: "bq_peaking", freq: 5200, q: 2.20, gain: -1.0 },
      { type: "bq_peaking", freq: 8000, q: 2.40, gain: -1.5 },
      { type: "bq_highshelf", freq: 11000, q: 0.71, gain: 1.0 }
    ]
  },
  {
    name: "IEF Neutral",
    bands: [
      { type: "bq_lowshelf", freq: 85, q: 0.71, gain: 2.5 },
      { type: "bq_peaking", freq: 180, q: 1.20, gain: -1.0 },
      { type: "bq_peaking", freq: 450, q: 1.40, gain: 0.0 },
      { type: "bq_peaking", freq: 1100, q: 1.40, gain: 0.0 },
      { type: "bq_peaking", freq: 2800, q: 1.60, gain: 1.5 },
      { type: "bq_peaking", freq: 5500, q: 2.00, gain: -0.5 },
      { type: "bq_peaking", freq: 8500, q: 2.20, gain: -1.0 },
      { type: "bq_highshelf", freq: 12000, q: 0.71, gain: 0.5 }
    ]
  },
  {
    name: "V-Shape",
    bands: [
      { type: "bq_lowshelf", freq: 95, q: 0.71, gain: 5.0 },
      { type: "bq_peaking", freq: 180, q: 1.20, gain: 2.0 },
      { type: "bq_peaking", freq: 500, q: 1.20, gain: -2.0 },
      { type: "bq_peaking", freq: 1200, q: 1.30, gain: -2.0 },
      { type: "bq_peaking", freq: 3000, q: 1.50, gain: 1.5 },
      { type: "bq_peaking", freq: 6000, q: 1.60, gain: 3.5 },
      { type: "bq_peaking", freq: 9000, q: 1.80, gain: 3.0 },
      { type: "bq_highshelf", freq: 12000, q: 0.71, gain: 2.5 }
    ]
  },
  {
    name: "Vocal",
    bands: [
      { type: "bq_lowshelf", freq: 90, q: 0.71, gain: -1.5 },
      { type: "bq_peaking", freq: 200, q: 1.20, gain: -1.0 },
      { type: "bq_peaking", freq: 500, q: 1.30, gain: 0.5 },
      { type: "bq_peaking", freq: 1500, q: 1.30, gain: 2.5 },
      { type: "bq_peaking", freq: 3000, q: 1.40, gain: 3.5 },
      { type: "bq_peaking", freq: 5000, q: 1.80, gain: 1.5 },
      { type: "bq_peaking", freq: 8000, q: 2.00, gain: -1.0 },
      { type: "bq_highshelf", freq: 12000, q: 0.71, gain: 0.0 }
    ]
  },
  {
    name: "Bass Boost",
    bands: [
      { type: "bq_lowshelf", freq: 100, q: 0.71, gain: 6.5 },
      { type: "bq_peaking", freq: 170, q: 1.10, gain: 3.0 },
      { type: "bq_peaking", freq: 400, q: 1.40, gain: 0.0 },
      { type: "bq_peaking", freq: 1000, q: 1.40, gain: 0.0 },
      { type: "bq_peaking", freq: 2800, q: 1.50, gain: 1.5 },
      { type: "bq_peaking", freq: 5000, q: 1.80, gain: 0.5 },
      { type: "bq_peaking", freq: 8000, q: 2.00, gain: 0.0 },
      { type: "bq_highshelf", freq: 12000, q: 0.71, gain: 1.0 }
    ]
  }
];

function cloneBands(bands) {
  var out = [];
  for (var i = 0; i < bands.length; i++) {
    var b = bands[i];
    out.push({
      type: String(b.type || "bq_peaking"),
      freq: Number(b.freq || 1000),
      q: Number(b.q || 1.0),
      gain: Number(b.gain || 0.0)
    });
  }
  return out;
}

function sanitizePlain(text) {
  return String(text || "").replace(/[<>]/g, "");
}

function formatFreqShort(hz) {
  if (hz >= 1000) {
    var k = hz / 1000.0;
    return (Math.abs(k - Math.round(k)) < 0.05 ? Math.round(k) : k.toFixed(1)) + "k";
  }
  return String(Math.round(hz));
}

// RBJ Audio EQ Cookbook biquad magnitude response in dB at frequency f (Hz).
function biquadDb(band, f, sampleRate) {
  var gain = Number(band.gain || 0);
  if (Math.abs(gain) < 0.001) return 0.0;

  var fs = sampleRate || 48000.0;
  var f0 = Math.max(20.0, Math.min(fs * 0.45, Number(band.freq || 1000)));
  var q = Math.max(0.3, Math.min(10.0, Number(band.q || 1.0)));

  var A = Math.pow(10.0, gain / 40.0);
  var w0 = 2.0 * Math.PI * f0 / fs;
  var cosw0 = Math.cos(w0);
  var sinw0 = Math.sin(w0);
  var alpha = sinw0 / (2.0 * q);

  var b0, b1, b2, a0, a1, a2;
  if (band.type === "bq_lowshelf") {
    var sqA = Math.sqrt(A);
    var twoSqAlpha = 2.0 * sqA * alpha;
    b0 = A * ((A + 1.0) - (A - 1.0) * cosw0 + twoSqAlpha);
    b1 = 2.0 * A * ((A - 1.0) - (A + 1.0) * cosw0);
    b2 = A * ((A + 1.0) - (A - 1.0) * cosw0 - twoSqAlpha);
    a0 = (A + 1.0) + (A - 1.0) * cosw0 + twoSqAlpha;
    a1 = -2.0 * ((A - 1.0) + (A + 1.0) * cosw0);
    a2 = (A + 1.0) + (A - 1.0) * cosw0 - twoSqAlpha;
  } else if (band.type === "bq_highshelf") {
    var sqAh = Math.sqrt(A);
    var twoSqAlphah = 2.0 * sqAh * alpha;
    b0 = A * ((A + 1.0) + (A - 1.0) * cosw0 + twoSqAlphah);
    b1 = -2.0 * A * ((A - 1.0) + (A + 1.0) * cosw0);
    b2 = A * ((A + 1.0) + (A - 1.0) * cosw0 - twoSqAlphah);
    a0 = (A + 1.0) - (A - 1.0) * cosw0 + twoSqAlphah;
    a1 = 2.0 * ((A - 1.0) - (A + 1.0) * cosw0);
    a2 = (A + 1.0) - (A - 1.0) * cosw0 - twoSqAlphah;
  } else {
    // bq_peaking
    b0 = 1.0 + alpha * A;
    b1 = -2.0 * cosw0;
    b2 = 1.0 - alpha * A;
    a0 = 1.0 + alpha / A;
    a1 = -2.0 * cosw0;
    a2 = 1.0 - alpha / A;
  }

  var w = 2.0 * Math.PI * f / fs;
  var cw = Math.cos(w);
  var sw = Math.sin(w);
  var c2w = Math.cos(2.0 * w);
  var s2w = Math.sin(2.0 * w);

  var numRe = b0 + b1 * cw + b2 * c2w;
  var numIm = -(b1 * sw + b2 * s2w);
  var denRe = a0 + a1 * cw + a2 * c2w;
  var denIm = -(a1 * sw + a2 * s2w);

  var magSq = (numRe * numRe + numIm * numIm) / Math.max(1e-18, denRe * denRe + denIm * denIm);
  return 10.0 * Math.log(Math.max(1e-18, magSq)) / Math.LN10;
}

function totalResponseDb(bands, f) {
  var sum = 0.0;
  for (var i = 0; i < bands.length; i++) {
    sum += biquadDb(bands[i], f, 48000.0);
  }
  return sum;
}
