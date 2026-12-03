/* Modul visualisasi SVG ringan GlucoSafe (tanpa CDN, patuh CSP style-src/script-src 'self') */

(function () {
  const SVG_NS = "http://www.w3.org/2000/svg";

  function svgEl(tag, attrs, textContent) {
    const el = document.createElementNS(SVG_NS, tag);
    if (attrs) {
      Object.keys(attrs).forEach(function (key) {
        el.setAttribute(key, String(attrs[key]));
      });
    }
    if (textContent !== undefined) {
      el.textContent = textContent;
    }
    return el;
  }

  function shortAlgoLabel(model) {
    const ver = model.version || "";
    if (ver.includes("ann")) return "ANN";
    if (ver.includes("svm")) return "SVM";
    if (ver.includes("knn")) return "KNN";
    if (ver.includes("rf")) return "RF";
    if (ver.includes("nb")) return "Naive Bayes";
    return ver.slice(0, 10);
  }

  function renderAlgorithmChart(container, models, metricKey) {
    if (!container) return;
    container.innerHTML = "";

    if (!models || !models.length) {
      const empty = document.createElement("div");
      empty.className = "chart-empty";
      empty.textContent = "Belum ada data evaluasi model di Model Registry.";
      container.appendChild(empty);
      return;
    }

    const metricNames = {
      roc_auc: "ROC-AUC",
      recall_score: "Recall (Sensitivity)",
      f1_score: "F1-Score",
      accuracy: "Accuracy",
    };
    const metricLabel = metricNames[metricKey] || "ROC-AUC";

    const width = 520;
    const height = 225;
    const pad = { top: 24, right: 16, bottom: 42, left: 42 };
    const plotW = width - pad.left - pad.right;
    const plotH = height - pad.top - pad.bottom;

    const svg = svgEl("svg", {
      viewBox: `0 0 ${width} ${height}`,
      class: "chart-svg",
      role: "img",
      "aria-label": `Grafik perbandingan ${metricLabel} untuk 5 algoritma klasifikasi GlucoSafe`,
    });

    // Gridlines 0%, 25%, 50%, 75%, 100%
    [0, 25, 50, 75, 100].forEach(function (pct) {
      const y = pad.top + plotH - (pct / 100) * plotH;
      svg.appendChild(
        svgEl("line", {
          x1: pad.left,
          y1: y,
          x2: width - pad.right,
          y2: y,
          class: "chart-grid-line",
        })
      );
      svg.appendChild(
        svgEl(
          "text",
          {
            x: pad.left - 8,
            y: y + 4,
            "text-anchor": "end",
            class: "chart-axis-text",
          },
          `${pct}%`
        )
      );
    });

    const readout = document.createElement("div");
    readout.className = "chart-readout tabular";
    readout.textContent = `Arahkan kursor atau fokus ke batang grafik untuk rincian ${metricLabel}.`;

    const slotW = plotW / models.length;
    const barW = Math.min(54, slotW * 0.56);

    models.forEach(function (m, idx) {
      const rawVal = m[metricKey];
      const pct = rawVal !== null && rawVal !== undefined ? Number(rawVal) * 100 : 0;
      const barH = Math.max(2, (pct / 100) * plotH);
      const x = pad.left + idx * slotW + (slotW - barW) / 2;
      const y = pad.top + plotH - barH;

      const bar = svgEl("rect", {
        x: x.toFixed(1),
        y: y.toFixed(1),
        width: barW.toFixed(1),
        height: barH.toFixed(1),
        rx: 5,
        class: `chart-bar ${m.is_active ? "is-active" : "is-muted"}`,
        tabindex: "0",
      });

      const tipText = `${m.algorithm} (${m.version}): ${metricLabel} ${pct.toFixed(2)}%${m.is_active ? " [Aktif]" : ""}`;
      bar.appendChild(svgEl("title", null, tipText));

      const showTip = function () {
        readout.textContent = tipText;
      };
      bar.addEventListener("mouseenter", showTip);
      bar.addEventListener("focus", showTip);

      svg.appendChild(bar);

      svg.appendChild(
        svgEl(
          "text",
          {
            x: (x + barW / 2).toFixed(1),
            y: (y - 6).toFixed(1),
            "text-anchor": "middle",
            class: "chart-bar-label",
          },
          `${pct.toFixed(1)}%`
        )
      );

      svg.appendChild(
        svgEl(
          "text",
          {
            x: (x + barW / 2).toFixed(1),
            y: height - 20,
            "text-anchor": "middle",
            class: "chart-axis-text",
          },
          shortAlgoLabel(m)
        )
      );

      if (m.is_active) {
        svg.appendChild(
          svgEl(
            "text",
            {
              x: (x + barW / 2).toFixed(1),
              y: height - 6,
              "text-anchor": "middle",
              class: "chart-bar-label",
            },
            "(Aktif)"
          )
        );
      }
    });

    container.appendChild(svg);
    container.appendChild(readout);
  }

  function renderAgeRiskChart(container, clinicalStats) {
    if (!container) return;
    container.innerHTML = "";

    const total = clinicalStats ? Number(clinicalStats.total_records || 0) : 0;
    const byAge = (clinicalStats && clinicalStats.by_age) || [];

    if (!total || !byAge.length) {
      const empty = document.createElement("div");
      empty.className = "chart-empty";
      empty.innerHTML =
        "<strong>Belum ada data distribusi risiko usia.</strong><br>" +
        "Jalankan simulasi pada Live Clinical Workbench atau unggah CSV di tab Dataset Manager.";
      container.appendChild(empty);
      return;
    }

    const width = 680;
    const height = 225;
    const pad = { top: 24, right: 16, bottom: 48, left: 42 };
    const plotW = width - pad.left - pad.right;
    const plotH = height - pad.top - pad.bottom;

    const svg = svgEl("svg", {
      viewBox: `0 0 ${width} ${height}`,
      class: "chart-svg",
      role: "img",
      "aria-label": "Grafik rata-rata estimasi risiko diabetes per kelompok usia BRFSS 1 sampai 13",
    });

    [0, 25, 50, 75, 100].forEach(function (pct) {
      const y = pad.top + plotH - (pct / 100) * plotH;
      svg.appendChild(
        svgEl("line", {
          x1: pad.left,
          y1: y,
          x2: width - pad.right,
          y2: y,
          class: "chart-grid-line",
        })
      );
      svg.appendChild(
        svgEl(
          "text",
          {
            x: pad.left - 8,
            y: y + 4,
            "text-anchor": "end",
            class: "chart-axis-text",
          },
          `${pct}%`
        )
      );
    });

    const readout = document.createElement("div");
    readout.className = "chart-readout tabular";
    readout.textContent = "Arahkan kursor atau fokus ke batang kelompok usia untuk melihat rata-rata risiko & BMI.";

    const slotW = plotW / byAge.length;
    const barW = Math.min(30, slotW * 0.62);

    byAge.forEach(function (bucket, idx) {
      const avgRisk = Number(bucket.avg_risk || 0);
      const count = Number(bucket.count || 0);
      const barH = count > 0 ? Math.max(3, (Math.min(avgRisk, 100) / 100) * plotH) : 2;
      const x = pad.left + idx * slotW + (slotW - barW) / 2;
      const y = pad.top + plotH - barH;

      let toneClass = "is-muted";
      if (count > 0) {
        toneClass = avgRisk >= 45 ? "is-high" : avgRisk >= 20 ? "is-mid" : "is-low";
      }

      const bar = svgEl("rect", {
        x: x.toFixed(1),
        y: y.toFixed(1),
        width: barW.toFixed(1),
        height: barH.toFixed(1),
        rx: 4,
        class: `chart-bar ${toneClass}`,
        tabindex: "0",
      });

      const detailText =
        count > 0
          ? `Usia ${bucket.age_label}: Rata-rata risiko ${avgRisk.toFixed(1)}% | ${count} data | Rata-rata BMI ${bucket.avg_bmi} | Tinggi: ${bucket.high_risk_pct}%`
          : `Usia ${bucket.age_label}: Belum ada data tercatat.`;
      bar.appendChild(svgEl("title", null, detailText));

      const showTip = function () {
        readout.textContent = detailText;
      };
      bar.addEventListener("mouseenter", showTip);
      bar.addEventListener("focus", showTip);

      svg.appendChild(bar);

      if (count > 0) {
        svg.appendChild(
          svgEl(
            "text",
            {
              x: (x + barW / 2).toFixed(1),
              y: (y - 5).toFixed(1),
              "text-anchor": "middle",
              class: "chart-bar-label",
            },
            `${avgRisk.toFixed(0)}%`
          )
        );
      }

      const shortAge = String(bucket.age_label || "").replace(" thn", "");
      svg.appendChild(
        svgEl(
          "text",
          {
            x: (x + barW / 2).toFixed(1),
            y: height - 18,
            "text-anchor": "middle",
            class: "chart-axis-text",
          },
          shortAge
        )
      );
    });

    container.appendChild(svg);
    container.appendChild(readout);
  }

  window.GlucoCharts = {
    renderAlgorithmChart: renderAlgorithmChart,
    renderAgeRiskChart: renderAgeRiskChart,
  };
})();
