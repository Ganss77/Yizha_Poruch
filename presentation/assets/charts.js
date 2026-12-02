/* Charts for the presentation (Chart.js, fixed canvas sizes so they also render on hidden slides).
   All numbers come from sql/results/*.csv (result_final_kp1..kp7) and notebooks/01_eda_tests.ipynb, 02_model.ipynb. */
(function () {
  var BLUE = '#2a6fb0', ORANGE = '#d9822b', GREY = '#b9c6d8', INK = '#0f1b2d', MUTED = '#5b6b80', GRID = '#e8edf3', GREEN = '#2e8b6a';

  Chart.defaults.animation = false;
  Chart.defaults.responsive = false;
  Chart.defaults.devicePixelRatio = 2;
  Chart.defaults.font.family = "'Inter', 'Segoe UI', Helvetica, Arial, sans-serif";
  Chart.defaults.font.size = 21;
  Chart.defaults.color = MUTED;
  Chart.defaults.plugins.legend.display = false;
  Chart.defaults.plugins.tooltip.enabled = false;

  // draws the value next to every bar / selected points
  var valueLabels = {
    id: 'valueLabels',
    afterDatasetsDraw: function (chart, args, opts) {
      if (!opts || !opts.format) return;
      var ctx = chart.ctx, horizontal = chart.options.indexAxis === 'y';
      chart.data.datasets.forEach(function (ds, di) {
        chart.getDatasetMeta(di).data.forEach(function (el, i) {
          var v = ds.data[i];
          if (v === null || v === undefined) return;
          ctx.save();
          ctx.fillStyle = INK; ctx.font = "700 " + (opts.size || 23) + "px Inter, sans-serif";
          if (horizontal) { ctx.textAlign = 'left'; ctx.textBaseline = 'middle'; ctx.fillText(opts.format(v, di, i), el.x + 12, el.y); }
          else { ctx.textAlign = 'center'; ctx.textBaseline = 'bottom'; ctx.fillText(opts.format(v, di, i), el.x, el.y - 8); }
          ctx.restore();
        });
      });
    }
  };
  var pointLabels = {
    id: 'pointLabels',
    afterDatasetsDraw: function (chart, args, opts) {
      if (!opts || !opts.items) return;
      var ctx = chart.ctx;
      opts.items.forEach(function (it) {
        var el = chart.getDatasetMeta(it.ds).data[it.i];
        ctx.save(); ctx.fillStyle = it.color; ctx.font = '700 23px Inter, sans-serif';
        ctx.textAlign = it.align || 'center'; ctx.textBaseline = 'middle';
        ctx.fillText(it.text, el.x + (it.dx || 0), el.y + (it.dy || 0)); ctx.restore();
      });
    }
  };

  function make(id, cfg) {
    var el = document.getElementById(id);
    if (!el) return;
    cfg.plugins = (cfg.plugins || []).concat([valueLabels, pointLabels]);
    new Chart(el.getContext('2d'), cfg);
  }
  var axisY = function (o) { return Object.assign({ grid: { color: GRID }, border: { display: false }, ticks: { padding: 8 } }, o || {}); };
  var axisX = function (o) { return Object.assign({ grid: { display: false }, border: { color: '#c9d3e0' }, ticks: { padding: 8 } }, o || {}); };
  var round = function (n, d) { var k = Math.pow(10, d || 0); return Math.round(n * k) / k; };

  function init() {
    // KQ1: monthly GMV 2024 vs 2025 (M UAH)
    var m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    var g24 = [722870, 762744, 835964, 863612, 908296, 860943, 818714, 964382, 1038735, 1271594, 1424123, 1641108].map(function (x) { return x / 1e6; });
    var g25 = [1620174, 1497278, 1601279, 1421181, 1440517, 1333006, 1275594, 1482507, 1570652, 1864852, 2034062, 2339360].map(function (x) { return x / 1e6; });
    make('c_kq1', {
      type: 'line',
      data: { labels: m, datasets: [
        { label: '2024', data: g24, borderColor: GREY, backgroundColor: GREY, borderWidth: 5, pointRadius: 0, tension: .3 },
        { label: '2025', data: g25, borderColor: BLUE, backgroundColor: BLUE, borderWidth: 6, pointRadius: 0, tension: .3 }
      ] },
      options: { layout: { padding: { top: 10, right: 40 } },
        scales: { x: axisX(), y: axisY({ min: 0, max: 2.5, ticks: { stepSize: 0.5, callback: function (v) { return v.toFixed(1) + 'M'; } } }) },
        plugins: { pointLabels: { items: [
          { ds: 0, i: 0, text: '0.72M', color: MUTED, dy: 28, dx: 22 },
          { ds: 0, i: 11, text: '1.64M', color: MUTED, dy: 34, dx: 8 },
          { ds: 1, i: 0, text: '1.62M', color: BLUE, dy: -24 },
          { ds: 1, i: 11, text: '2.34M', color: BLUE, dy: -24, dx: -20 },
          { ds: 1, i: 6, text: 'Jul dip', color: ORANGE, dy: 34 }
        ] } } }
    });

    // KQ2: platform revenue share by cuisine (%)
    var cu = ['Pizza', 'Sushi', 'Asian', 'Burgers', 'Ukrainian', 'Healthy', 'Georgian', 'Desserts', 'Coffee'];
    var cs = [22.5, 22.5, 11.7, 10.6, 10.5, 7.7, 6.5, 6.2, 1.8];
    make('c_kq2', {
      type: 'bar',
      data: { labels: cu, datasets: [{ data: cs, backgroundColor: cs.map(function (v, i) { return i < 2 ? BLUE : GREY; }), borderRadius: 8, barThickness: 40 }] },
      options: { indexAxis: 'y', layout: { padding: { right: 70 } },
        scales: { x: axisY({ min: 0, max: 25, ticks: { stepSize: 5, callback: function (v) { return v + '%'; } } }), y: axisX({ ticks: { font: { size: 23, weight: 600 }, color: INK } }) },
        plugins: { valueLabels: { format: function (v) { return v.toFixed(1) + '%'; } } } }
    });

    // KQ3: late share by factor (%)
    var lf = [['Clear weather', 25.0, 0], ['Rain', 36.4, 1], ['Snow', 48.2, 1], ['Scooter', 18.8, 0], ['Car', 22.9, 0], ['Bike', 41.4, 1],
              ['Off-peak hours', 19.6, 0], ['Peak hours (12-13, 18-20)', 38.7, 1], ['Courier > 180 days', 25.3, 0], ['Courier < 60 days', 45.7, 1]];
    make('c_kq3', {
      type: 'bar',
      data: { labels: lf.map(function (x) { return x[0]; }), datasets: [{ data: lf.map(function (x) { return x[1]; }), backgroundColor: lf.map(function (x) { return x[2] ? ORANGE : GREY; }), borderRadius: 7, barThickness: 34 }] },
      options: { indexAxis: 'y', layout: { padding: { right: 70 } },
        scales: { x: axisY({ min: 0, max: 50, ticks: { stepSize: 10, callback: function (v) { return v + '%'; } } }), y: axisX({ ticks: { font: { size: 22, weight: 600 }, color: INK } }) },
        plugins: { valueLabels: { format: function (v) { return v.toFixed(1) + '%'; }, size: 22 } } }
    });

    // KQ4: average rating by lateness
    make('c_kq4', {
      type: 'bar',
      data: { labels: ['On time', 'Up to 10 min late', '10-20 min late', 'Over 20 min late'], datasets: [{ data: [4.51, 3.45, 3.07, 2.56], backgroundColor: [BLUE, '#e6ad6b', '#dd9244', ORANGE], borderRadius: 10, barThickness: 120 }] },
      options: { layout: { padding: { top: 34 } },
        scales: { x: axisX({ ticks: { font: { size: 22, weight: 600 }, color: INK } }), y: axisY({ min: 0, max: 5, ticks: { stepSize: 1 } }) },
        plugins: { valueLabels: { format: function (v) { return v.toFixed(2); }, size: 28 } } }
    });

    // KQ5: revenue per customer vs CAC
    var ch = ['Referral', 'Organic', 'Google Ads', 'Instagram', 'TikTok'];
    make('c_kq5', {
      type: 'bar',
      data: { labels: ch, datasets: [
        { label: 'Revenue per customer', data: [1551, 1093, 974, 649, 365], backgroundColor: BLUE, borderRadius: 8, barThickness: 62 },
        { label: 'CAC', data: [100, 0, 403, 366, 414], backgroundColor: ORANGE, borderRadius: 8, barThickness: 62 }
      ] },
      options: { layout: { padding: { top: 34 } },
        scales: { x: axisX({ ticks: { font: { size: 22, weight: 600 }, color: INK } }), y: axisY({ min: 0, max: 1800, ticks: { stepSize: 600 } }) },
        plugins: { legend: { display: true, position: 'top', align: 'end', labels: { boxWidth: 18, boxHeight: 18, font: { size: 22 }, color: INK } },
          valueLabels: { format: function (v) { return v === 0 ? '0' : v.toLocaleString('en-US'); }, size: 21 } } }
    });

    // KQ6: platform revenue per order by promo
    make('c_kq6', {
      type: 'bar',
      data: { labels: ['No promo', 'FREEDEL', 'SUMMER10', 'FRIDAY15', 'WELCOME20'], datasets: [{ data: [140.3, 117.7, 85.2, 52.7, 41.3], backgroundColor: [BLUE, '#e6ad6b', '#e09a52', '#dc8a35', ORANGE], borderRadius: 10, barThickness: 112 }] },
      options: { layout: { padding: { top: 34 } },
        scales: { x: axisX({ ticks: { font: { size: 22, weight: 600 }, color: INK } }), y: axisY({ min: 0, max: 160, ticks: { stepSize: 40 } }) },
        plugins: { valueLabels: { format: function (v) { return Math.round(v) + ' UAH'; }, size: 25 } } }
    });

    // KQ7: conversion by platform, control vs treatment
    make('c_kq7', {
      type: 'bar',
      data: { labels: ['All users', 'iOS', 'Android', 'Web'], datasets: [
        { label: 'Control (old checkout)', data: [11.20, 11.45, 11.60, 9.12], backgroundColor: GREY, borderRadius: 8, barThickness: 78 },
        { label: 'Treatment (new checkout)', data: [12.42, 13.46, 12.07, 10.39], backgroundColor: BLUE, borderRadius: 8, barThickness: 78 }
      ] },
      options: { layout: { padding: { top: 34 } },
        scales: { x: axisX({ ticks: { font: { size: 23, weight: 600 }, color: INK } }), y: axisY({ min: 0, max: 16, ticks: { stepSize: 4, callback: function (v) { return v + '%'; } } }) },
        plugins: { legend: { display: true, position: 'top', align: 'end', labels: { boxWidth: 18, boxHeight: 18, font: { size: 22 }, color: INK } },
          valueLabels: { format: function (v) { return v.toFixed(2); }, size: 21 } } }
    });

    // Python: test-set MAE of the delivery-time models
    var mm = [['Train mean', 8.95], ['Promised time (today)', 8.53], ['Linear regression', 4.50], ['Ridge', 4.50], ['LASSO', 4.50], ['XGBoost', 4.18]];
    make('c_model', {
      type: 'bar',
      data: { labels: mm.map(function (x) { return x[0]; }), datasets: [{ data: mm.map(function (x) { return x[1]; }), backgroundColor: mm.map(function (x, i) { return i === 5 ? BLUE : (i < 2 ? GREY : '#8fb3da'); }), borderRadius: 8, barThickness: 44 }] },
      options: { indexAxis: 'y', layout: { padding: { right: 90 } },
        scales: { x: axisY({ min: 0, max: 10, ticks: { stepSize: 2, callback: function (v) { return v + ' min'; } } }), y: axisX({ ticks: { font: { size: 23, weight: 600 }, color: INK } }) },
        plugins: { valueLabels: { format: function (v) { return v.toFixed(2) + ' min'; }, size: 23 } } }
    });
  }

  var go = function () { try { init(); } catch (e) { console.error(e); } };
  if (document.fonts && document.fonts.load) {
    Promise.all([document.fonts.load('600 22px Inter'), document.fonts.load('700 22px Inter'), document.fonts.load('800 22px Inter')]).then(go, go);
  } else { go(); }
})();
