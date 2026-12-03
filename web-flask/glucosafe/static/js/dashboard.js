/* Pengendali interaktif Konsol Admin GlucoSafe (CSP-safe, tanpa inline script/style) */

(function () {
  function escHtml(value) {
    return String(value === null || value === undefined ? "" : value)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function formatPct(val) {
    if (val === null || val === undefined || Number.isNaN(Number(val))) return "-";
    return (Number(val) * 100).toFixed(2) + "%";
  }

  function formatIdNumber(num) {
    return Number(num || 0)
      .toString()
      .replace(/\B(?=(\d{3})+(?!\d))/g, ".");
  }

  function setBanner(el, type, message) {
    if (!el) return;
    el.className = "state-banner";
    if (!message) {
      el.classList.add("is-hidden");
      el.textContent = "";
      return;
    }
    el.classList.add("is-" + type);
    el.textContent = message;
  }

  document.addEventListener("DOMContentLoaded", function () {
    const root = document.getElementById("dashboard-root");
    if (!root) return;

    const csrfToken = root.dataset.csrf || "";
    const urls = {
      overview: root.dataset.overviewUrl,
      workbench: root.dataset.workbenchUrl,
      telemetry: root.dataset.telemetryUrl,
      models: root.dataset.modelsUrl,
      clinical: root.dataset.clinicalUrl,
      audit: root.dataset.auditUrl,
      datasets: root.dataset.datasetsUrl,
      datasetsProcess: root.dataset.datasetsProcessUrl,
      password: root.dataset.passwordUrl,
      downloadBase: root.dataset.downloadBase,
    };

    let overviewState = null;
    let currentAlgoMetric = "roc_auc";
    let telemetryReqSeq = 0;
    let auditReqSeq = 0;

    const initialScript = document.getElementById("initial-overview-data");
    if (initialScript) {
      try {
        overviewState = JSON.parse(initialScript.textContent || "{}");
      } catch (_) {
        overviewState = null;
      }
    }

    // ---- 1. Render Overview (KPI, Charts, Models, Clinical tables) ----

    function renderOverview(data) {
      if (!data) return;
      overviewState = data;

      const ms = data.model_status || {};
      const m = data.active_metrics || {};
      const lat = data.latency_stats || {};
      const sch = data.schema_summary || {};
      const counts = data.tab_counts || {};

      // Header model badge
      const headerModelBadge = document.getElementById("header-model-badge");
      const headerModelLabel = document.getElementById("header-model-label");
      if (headerModelBadge && headerModelLabel) {
        headerModelBadge.className = "status-tag " + (ms.model_ready ? "is-ok" : "is-warn");
        headerModelLabel.textContent = ms.model_ready ? "Model " + ms.version : "Model Belum Siap";
      }

      // KPI 1: ROC-AUC & Recall
      const rocEl = document.getElementById("kpi-roc-value");
      const recallEl = document.getElementById("kpi-recall-value");
      const rocBadge = document.getElementById("kpi-roc-badge");
      const algoFoot = document.getElementById("kpi-algo-foot");

      if (rocEl) rocEl.textContent = formatPct(m.roc_auc);
      if (recallEl) recallEl.textContent = formatPct(m.recall);
      if (rocBadge) {
        if (m.roc_auc !== null && m.roc_auc !== undefined && Number(m.roc_auc) >= 0.8) {
          rocBadge.className = "status-tag is-ok";
          rocBadge.textContent = "LULUS >= 80%";
        } else if (m.roc_auc !== null && m.roc_auc !== undefined) {
          rocBadge.className = "status-tag is-warn";
          rocBadge.textContent = "PERLU TINJAUAN";
        } else {
          rocBadge.className = "status-tag is-neutral";
          rocBadge.textContent = "BELUM TERUKUR";
        }
      }
      if (algoFoot) {
        algoFoot.innerHTML =
          "Aktif: <strong>" +
          escHtml(ms.algorithm || "Belum ada model aktif") +
          "</strong>" +
          (ms.version ? " (<code>" + escHtml(ms.version) + "</code>)" : "");
      }

      // KPI 2: F1, Accuracy, Precision
      const f1El = document.getElementById("kpi-f1-value");
      const accPrecFoot = document.getElementById("kpi-acc-prec-foot");
      if (f1El) f1El.textContent = formatPct(m.f1);
      if (accPrecFoot) {
        accPrecFoot.innerHTML =
          "F1-Score | Akurasi: <strong>" +
          escHtml(formatPct(m.accuracy)) +
          "</strong> | Presisi: <strong>" +
          escHtml(formatPct(m.precision)) +
          "</strong>";
      }

      // KPI 3: Latency
      const latVal = document.getElementById("kpi-latency-value");
      const latBadge = document.getElementById("kpi-latency-badge");
      const totalInf = document.getElementById("kpi-total-inferences");
      if (latVal) {
        latVal.textContent =
          lat.avg_latency_ms !== null && lat.avg_latency_ms !== undefined
            ? Number(lat.avg_latency_ms).toFixed(2) + " ms"
            : "Belum ada";
      }
      if (latBadge) {
        if (lat.avg_latency_ms === null || lat.avg_latency_ms === undefined) {
          latBadge.className = "status-tag is-neutral";
          latBadge.textContent = "BELUM ADA DATA";
        } else if (lat.nfr_passed) {
          latBadge.className = "status-tag is-ok";
          latBadge.textContent = "NFR < 500ms";
        } else {
          latBadge.className = "status-tag is-danger";
          latBadge.textContent = "MELEBIHI NFR";
        }
      }
      if (totalInf) totalInf.textContent = String(lat.total_inferences || 0);

      // KPI 4: Schema
      const rowsEl = document.getElementById("kpi-dataset-rows");
      const schemaFoot = document.getElementById("kpi-schema-foot");
      if (rowsEl) {
        rowsEl.innerHTML =
          escHtml(formatIdNumber(sch.brfss_reference_rows || 63197)) +
          ' <span class="kpi-unit">baris latih</span>';
      }
      if (schemaFoot) {
        schemaFoot.textContent =
          "15 Fitur BRFSS | " +
          (sch.table_count || 0) +
          " Tabel | " +
          (sch.active_admins_count || 0) +
          " Admin";
      }

      // Tab counts
      const countMap = {
        "count-telemetry": counts.telemetry,
        "count-models": counts.models,
        "count-clinical": counts.clinical,
        "count-audit": counts.audit,
        "count-datasets": counts.datasets,
      };
      Object.keys(countMap).forEach(function (id) {
        const node = document.getElementById(id);
        if (node && countMap[id] !== undefined) node.textContent = String(countMap[id]);
      });

      // Clinical chart subtitle & badge
      const clinTotal = document.getElementById("clinical-chart-total");
      const clinSub = document.getElementById("clinical-chart-subtitle");
      const clinNote = document.getElementById("clinical-source-note");
      const cs = data.clinical_stats || {};
      if (clinTotal) clinTotal.textContent = formatIdNumber(cs.total_records || 0) + " catatan";
      if (clinSub) {
        clinSub.innerHTML =
          "Rata-rata estimasi risiko (%) per kelompok usia BRFSS dari tabel <code>" +
          escHtml(cs.source_table || "prediction_logs") +
          "</code>.";
      }
      if (clinNote) {
        clinNote.innerHTML =
          "Agregasi klinis dihitung langsung dari tabel <code>" +
          escHtml(cs.source_table || "prediction_logs") +
          '</code> (total <strong class="tabular">' +
          escHtml(cs.total_records || 0) +
          "</strong> data).";
      }

      // Render both SVG charts
      if (window.GlucoCharts) {
        window.GlucoCharts.renderAlgorithmChart(
          document.getElementById("chart-algorithms"),
          data.models || [],
          currentAlgoMetric
        );
        window.GlucoCharts.renderAgeRiskChart(
          document.getElementById("chart-age-risk"),
          cs
        );
      }

      renderModelsTable(data.models || []);
      renderClinicalTables(cs);
    }

    function renderModelsTable(models) {
      const tbody = document.getElementById("models-tbody");
      if (!tbody) return;
      if (!models.length) {
        tbody.innerHTML = '<tr><td colspan="8" class="empty-cell">Belum ada model terdaftar.</td></tr>';
        return;
      }

      tbody.innerHTML = models
        .map(function (m) {
          let statusHtml = '<span class="status-tag is-muted">Benchmark Evaluasi</span>';
          let actionHtml = '<span class="small muted">Referensi saja</span>';
          if (m.is_active) {
            statusHtml = '<span class="status-tag is-ok">Aktif Produksi</span>';
            actionHtml = '<span class="small muted">Sedang dipakai</span>';
          } else if (m.is_deployable) {
            statusHtml = '<span class="status-tag is-neutral">Artefak Siap</span>';
            actionHtml =
              '<button type="button" class="btn btn-secondary btn-sm activate-model-btn" data-version="' +
              escHtml(m.version) +
              '">Aktifkan Model</button>';
          }

          return (
            "<tr>" +
            "<td><div><code>" +
            escHtml(m.version) +
            "</code> <strong>" +
            escHtml(m.algorithm) +
            '</strong></div><div class="small muted cell-wrap">' +
            escHtml(m.notes || "-") +
            "</div></td>" +
            "<td>" +
            statusHtml +
            "</td>" +
            '<td class="tabular">' +
            escHtml(formatPct(m.roc_auc)) +
            "</td>" +
            '<td class="tabular">' +
            escHtml(formatPct(m.recall_score)) +
            "</td>" +
            '<td class="tabular">' +
            escHtml(formatPct(m.f1_score)) +
            "</td>" +
            '<td class="tabular">' +
            escHtml(formatPct(m.accuracy)) +
            "</td>" +
            '<td class="tabular small">Sedang &gt;= ' +
            escHtml(m.threshold_medium) +
            "% | Tinggi &gt;= " +
            escHtml(m.threshold_high) +
            "%</td>" +
            "<td>" +
            actionHtml +
            "</td>" +
            "</tr>"
          );
        })
        .join("");
    }

    function renderClinicalTables(cs) {
      const bmiTbody = document.getElementById("clinical-bmi-tbody");
      const factorsTbody = document.getElementById("clinical-factors-tbody");
      const ageTbody = document.getElementById("clinical-age-tbody");
      const total = Number((cs && cs.total_records) || 0);

      if (bmiTbody) {
        const list = (cs && cs.by_bmi) || [];
        if (!total) {
          bmiTbody.innerHTML =
            '<tr><td colspan="4" class="empty-cell">Belum ada data untuk agregasi kategori BMI.</td></tr>';
        } else {
          bmiTbody.innerHTML = list
            .map(function (b) {
              return (
                "<tr>" +
                "<td><strong>" +
                escHtml(b.category) +
                "</strong></td>" +
                '<td class="tabular">' +
                escHtml(b.count) +
                "</td>" +
                '<td class="tabular">' +
                (b.count ? Number(b.avg_risk).toFixed(2) + "%" : "-") +
                "</td>" +
                '<td class="tabular">' +
                escHtml(b.high_risk_count) +
                " (" +
                Number(b.high_risk_pct || 0).toFixed(1) +
                "%)</td>" +
                "</tr>"
              );
            })
            .join("");
        }
      }

      if (factorsTbody) {
        const factors = (cs && cs.risk_factors) || [];
        if (!total) {
          factorsTbody.innerHTML =
            '<tr><td colspan="4" class="empty-cell">Belum ada data faktor risiko klinis.</td></tr>';
        } else {
          factorsTbody.innerHTML = factors
            .map(function (f) {
              return (
                "<tr>" +
                "<td><strong>" +
                escHtml(f.factor) +
                "</strong></td>" +
                '<td class="tabular">' +
                escHtml(f.positive_count) +
                " / " +
                escHtml(f.total_count) +
                "</td>" +
                '<td class="tabular">' +
                Number(f.prevalence_pct || 0).toFixed(1) +
                "%</td>" +
                '<td class="tabular">' +
                Number(f.high_risk_rate_pct || 0).toFixed(1) +
                "%</td>" +
                "</tr>"
              );
            })
            .join("");
        }
      }

      if (ageTbody) {
        const ages = (cs && cs.by_age) || [];
        if (!total) {
          ageTbody.innerHTML =
            '<tr><td colspan="6" class="empty-cell">Belum ada data skrining per kelompok usia.</td></tr>';
        } else {
          ageTbody.innerHTML = ages
            .map(function (a) {
              return (
                "<tr>" +
                '<td class="tabular"><code>' +
                escHtml(a.age_code) +
                "</code></td>" +
                "<td><strong>" +
                escHtml(a.age_label) +
                "</strong></td>" +
                '<td class="tabular">' +
                escHtml(a.count) +
                "</td>" +
                '<td class="tabular">' +
                (a.count ? Number(a.avg_bmi).toFixed(1) : "-") +
                "</td>" +
                '<td class="tabular">' +
                (a.count ? Number(a.avg_risk).toFixed(2) + "%" : "-") +
                "</td>" +
                '<td class="tabular">' +
                (a.count ? Number(a.high_risk_pct).toFixed(1) + "%" : "-") +
                "</td>" +
                "</tr>"
              );
            })
            .join("");
        }
      }
    }

    // ---- 2. Async Data Loaders ----

    async function fetchJson(url, options) {
      const res = await fetch(url, options || {});
      const body = await res.json().catch(function () {
        return { success: false, error: { message: "Respons server tidak valid." } };
      });
      if (!res.ok || body.success === false) {
        const msg = (body.error && body.error.message) || body.message || "Permintaan gagal.";
        throw new Error(msg);
      }
      return body;
    }

    async function loadOverview() {
      const body = await fetchJson(urls.overview);
      renderOverview(body.data);
    }

    async function loadTelemetry() {
      const reqId = ++telemetryReqSeq;
      const stateEl = document.getElementById("telemetry-state");
      const tbody = document.getElementById("telemetry-tbody");
      const q = (document.getElementById("filter-telemetry-search") || {}).value || "";
      const risk = (document.getElementById("filter-telemetry-label") || {}).value || "";
      const source = (document.getElementById("filter-telemetry-source") || {}).value || "";

      const params = new URLSearchParams({ limit: "30", offset: "0" });
      if (q.trim()) params.set("q", q.trim());
      if (risk) params.set("risk_label", risk);
      if (source) params.set("source", source);

      setBanner(stateEl, "loading", "Memuat data telemetri prediksi...");
      try {
        const body = await fetchJson(urls.telemetry + "?" + params.toString());
        if (reqId !== telemetryReqSeq) return;
        setBanner(stateEl, "", "");
        const items = (body.data && body.data.items) || [];
        if (!items.length) {
          tbody.innerHTML =
            '<tr><td colspan="7" class="empty-cell">Tidak ada catatan telemetri yang cocok dengan filter saat ini.</td></tr>';
          return;
        }
        tbody.innerHTML = items
          .map(function (row) {
            const srcLabel =
              row.source === "workbench"
                ? "Workbench"
                : row.source === "api_mobile"
                ? "API Mobile"
                : row.source;
            const riskCls = "is-" + String(row.risk_label || "").toLowerCase();
            const scoreTxt =
              row.risk_percent !== null && row.risk_percent !== undefined
                ? Number(row.risk_percent).toFixed(2) + "%"
                : "-";
            return (
              "<tr>" +
              '<td class="tabular muted">' +
              escHtml(row.created_at) +
              "</td>" +
              "<td><strong>" +
              escHtml(srcLabel) +
              '</strong><div class="small muted">' +
              escHtml(row.actor_name || "-") +
              "</div></td>" +
              '<td class="cell-wrap">' +
              escHtml(row.input_summary) +
              "</td>" +
              '<td class="tabular"><span class="risk-badge ' +
              escHtml(riskCls) +
              '">' +
              escHtml(row.risk_label) +
              '</span><span class="risk-num">' +
              escHtml(scoreTxt) +
              "</span></td>" +
              "<td><code>" +
              escHtml(row.model_version) +
              "</code></td>" +
              '<td class="tabular">' +
              Number(row.latency_ms || 0).toFixed(2) +
              " ms</td>" +
              "<td><code>" +
              escHtml(row.client_ip || "-") +
              "</code></td>" +
              "</tr>"
            );
          })
          .join("");
      } catch (err) {
        setBanner(stateEl, "error", "Gagal memuat telemetri: " + err.message);
      }
    }

    async function loadAudit() {
      const reqId = ++auditReqSeq;
      const stateEl = document.getElementById("audit-state");
      const tbody = document.getElementById("audit-tbody");
      const adminId = (document.getElementById("filter-audit-admin") || {}).value || "";
      const action = (document.getElementById("filter-audit-action") || {}).value || "";

      const params = new URLSearchParams({ limit: "35" });
      if (adminId) params.set("admin_id", adminId);
      if (action) params.set("action", action);

      setBanner(stateEl, "loading", "Memuat jejak audit...");
      try {
        const body = await fetchJson(urls.audit + "?" + params.toString());
        if (reqId !== auditReqSeq) return;
        setBanner(stateEl, "", "");
        const items = (body.data && body.data.items) || [];
        if (!items.length) {
          tbody.innerHTML =
            '<tr><td colspan="7" class="empty-cell">Belum ada catatan aktivitas yang sesuai filter.</td></tr>';
          return;
        }
        tbody.innerHTML = items
          .map(function (row) {
            const stCls = row.status === "SUCCESS" ? "is-ok" : "is-danger";
            return (
              "<tr>" +
              '<td class="tabular muted">' +
              escHtml(row.created_at) +
              "</td>" +
              "<td><strong>" +
              escHtml(row.admin_name) +
              "</strong></td>" +
              "<td><code>" +
              escHtml(row.action) +
              "</code></td>" +
              "<td><code>" +
              escHtml(row.target || "-") +
              "</code></td>" +
              '<td class="cell-wrap">' +
              escHtml(row.detail || "-") +
              "</td>" +
              '<td><span class="status-tag ' +
              stCls +
              '">' +
              escHtml(row.status) +
              "</span></td>" +
              "<td><code>" +
              escHtml(row.client_ip || "-") +
              "</code></td>" +
              "</tr>"
            );
          })
          .join("");
      } catch (err) {
        setBanner(stateEl, "error", "Gagal memuat audit trail: " + err.message);
      }
    }

    function renderDatasetsTable(data) {
      const tbody = document.getElementById("datasets-tbody");
      if (!tbody) return;
      const items = (data && data.items) || [];
      if (!items.length) {
        tbody.innerHTML =
          '<tr><td colspan="8" class="empty-cell">Belum ada riwayat pemrosesan CSV. Unggah berkas atau gunakan contoh CSV.</td></tr>';
        return;
      }
      tbody.innerHTML = items
        .map(function (b) {
          const dlUrl = b.result_token
            ? urls.downloadBase.replace("__TOKEN__", encodeURIComponent(b.result_token))
            : "";
          const actionCell =
            b.download_available && dlUrl
              ? '<a href="' + escHtml(dlUrl) + '" class="btn btn-secondary btn-sm">Unduh CSV</a>'
              : '<span class="small muted">Kedaluwarsa</span>';
          return (
            "<tr>" +
            '<td class="tabular muted">' +
            escHtml(b.created_at) +
            "</td>" +
            "<td><strong>" +
            escHtml(b.filename) +
            "</strong></td>" +
            "<td>" +
            escHtml(b.admin_name) +
            "</td>" +
            '<td class="tabular">' +
            escHtml(b.total_rows) +
            " / " +
            escHtml(b.valid_count) +
            " / " +
            escHtml(b.invalid_count) +
            "</td>" +
            '<td class="tabular">' +
            escHtml(b.saved_to_db_count) +
            "</td>" +
            "<td><code>" +
            escHtml(b.model_version || "-") +
            "</code></td>" +
            '<td class="tabular">' +
            Number(b.duration_ms || 0).toFixed(1) +
            " ms</td>" +
            "<td>" +
            actionCell +
            "</td>" +
            "</tr>"
          );
        })
        .join("");
    }

    async function loadDatasets() {
      const body = await fetchJson(urls.datasets);
      renderDatasetsTable(body.data);
    }

    // ---- 3. Chart Metric Switcher ----

    document.querySelectorAll("[data-algo-metric]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        currentAlgoMetric = btn.getAttribute("data-algo-metric") || "roc_auc";
        document.querySelectorAll("[data-algo-metric]").forEach(function (b) {
          const active = b === btn;
          b.classList.toggle("is-active", active);
          b.setAttribute("aria-pressed", active ? "true" : "false");
        });
        if (overviewState && window.GlucoCharts) {
          window.GlucoCharts.renderAlgorithmChart(
            document.getElementById("chart-algorithms"),
            overviewState.models || [],
            currentAlgoMetric
          );
        }
      });
    });

    // ---- 4. Tabs (Click + Keyboard Arrow Navigation per R-32) ----

    const tabButtons = Array.prototype.slice.call(document.querySelectorAll('[role="tab"]'));
    const tabPanels = {
      telemetry: document.getElementById("tab-panel-telemetry"),
      models: document.getElementById("tab-panel-models"),
      clinical: document.getElementById("tab-panel-clinical"),
      audit: document.getElementById("tab-panel-audit"),
      datasets: document.getElementById("tab-panel-datasets"),
    };

    function activateTab(tabName, moveFocus) {
      tabButtons.forEach(function (btn) {
        const isTarget = btn.getAttribute("data-tab") === tabName;
        btn.classList.toggle("is-active", isTarget);
        btn.setAttribute("aria-selected", isTarget ? "true" : "false");
        btn.setAttribute("tabindex", isTarget ? "0" : "-1");
        if (isTarget && moveFocus) btn.focus();
      });
      Object.keys(tabPanels).forEach(function (key) {
        const panel = tabPanels[key];
        if (panel) panel.classList.toggle("is-hidden", key !== tabName);
      });

      if (tabName === "telemetry") loadTelemetry();
      if (tabName === "audit") loadAudit();
      if (tabName === "datasets") loadDatasets();
    }

    tabButtons.forEach(function (btn, index) {
      btn.addEventListener("click", function () {
        activateTab(btn.getAttribute("data-tab"), false);
      });
      btn.addEventListener("keydown", function (e) {
        let nextIdx = null;
        if (e.key === "ArrowRight") nextIdx = (index + 1) % tabButtons.length;
        if (e.key === "ArrowLeft") nextIdx = (index - 1 + tabButtons.length) % tabButtons.length;
        if (e.key === "Home") nextIdx = 0;
        if (e.key === "End") nextIdx = tabButtons.length - 1;
        if (nextIdx !== null) {
          e.preventDefault();
          activateTab(tabButtons[nextIdx].getAttribute("data-tab"), true);
        }
      });
    });

    if (window.location.hash === "#tab-datasets") {
      activateTab("datasets", false);
    }

    // ---- 5. Live Clinical Workbench ----

    const heightInput = document.getElementById("wb-height");
    const weightInput = document.getElementById("wb-weight");
    const bmiInput = document.getElementById("wb-bmi");

    function recalcBmi() {
      if (!heightInput || !weightInput || !bmiInput) return;
      const h = parseFloat(heightInput.value);
      const w = parseFloat(weightInput.value);
      if (h >= 100 && h <= 220 && w >= 30 && w <= 250) {
        const bmi = w / ((h / 100) * (h / 100));
        bmiInput.value = bmi.toFixed(1);
      }
    }

    if (heightInput) heightInput.addEventListener("input", recalcBmi);
    if (weightInput) weightInput.addEventListener("input", recalcBmi);

    function applyWorkbenchPreset(values) {
      Object.keys(values).forEach(function (id) {
        const el = document.getElementById(id);
        if (!el) return;
        if (el.type === "checkbox") {
          el.checked = Boolean(values[id]);
        } else {
          el.value = String(values[id]);
        }
      });
      recalcBmi();
    }

    const presetLowBtn = document.getElementById("preset-low-btn");
    const presetHighBtn = document.getElementById("preset-high-btn");
    const presetResetBtn = document.getElementById("preset-reset-btn");

    if (presetLowBtn) {
      presetLowBtn.addEventListener("click", function () {
        applyWorkbenchPreset({
          "wb-sex": 0,
          "wb-age": 3,
          "wb-genhlth": 1,
          "wb-height": 162,
          "wb-weight": 56,
          "wb-menthlth": 0,
          "wb-physhlth": 0,
          "wb-highbp": false,
          "wb-highchol": false,
          "wb-stroke": false,
          "wb-heart": false,
          "wb-diffwalk": false,
          "wb-smoker": false,
          "wb-physact": true,
          "wb-fruits": true,
          "wb-veggies": true,
        });
      });
    }

    if (presetHighBtn) {
      presetHighBtn.addEventListener("click", function () {
        applyWorkbenchPreset({
          "wb-sex": 1,
          "wb-age": 10,
          "wb-genhlth": 4,
          "wb-height": 166,
          "wb-weight": 94,
          "wb-menthlth": 10,
          "wb-physhlth": 14,
          "wb-highbp": true,
          "wb-highchol": true,
          "wb-stroke": false,
          "wb-heart": true,
          "wb-diffwalk": true,
          "wb-smoker": true,
          "wb-physact": false,
          "wb-fruits": false,
          "wb-veggies": true,
        });
      });
    }

    if (presetResetBtn) {
      presetResetBtn.addEventListener("click", function () {
        const form = document.getElementById("workbench-form");
        if (form) form.reset();
        recalcBmi();
        const emptyEl = document.getElementById("wb-empty");
        const bodyEl = document.getElementById("wb-result-body");
        const errEl = document.getElementById("wb-error");
        if (emptyEl) emptyEl.classList.remove("is-hidden");
        if (bodyEl) bodyEl.classList.add("is-hidden");
        if (errEl) {
          errEl.classList.add("is-hidden");
          errEl.textContent = "";
        }
      });
    }

    const workbenchForm = document.getElementById("workbench-form");
    if (workbenchForm) {
      workbenchForm.addEventListener("submit", async function (e) {
        e.preventDefault();
        const submitBtn = document.getElementById("wb-submit-btn");
        const emptyEl = document.getElementById("wb-empty");
        const bodyEl = document.getElementById("wb-result-body");
        const errEl = document.getElementById("wb-error");

        const features = {
          Sex: Number(document.getElementById("wb-sex").value),
          Age: Number(document.getElementById("wb-age").value),
          GenHlth: Number(document.getElementById("wb-genhlth").value),
          height_cm: Number(document.getElementById("wb-height").value),
          weight_kg: Number(document.getElementById("wb-weight").value),
          BMI: Number(document.getElementById("wb-bmi").value),
          MentHlth: Number(document.getElementById("wb-menthlth").value),
          PhysHlth: Number(document.getElementById("wb-physhlth").value),
          HighBP: document.getElementById("wb-highbp").checked ? 1 : 0,
          HighChol: document.getElementById("wb-highchol").checked ? 1 : 0,
          Stroke: document.getElementById("wb-stroke").checked ? 1 : 0,
          HeartDiseaseorAttack: document.getElementById("wb-heart").checked ? 1 : 0,
          DiffWalk: document.getElementById("wb-diffwalk").checked ? 1 : 0,
          Smoker: document.getElementById("wb-smoker").checked ? 1 : 0,
          PhysActivity: document.getElementById("wb-physact").checked ? 1 : 0,
          Fruits: document.getElementById("wb-fruits").checked ? 1 : 0,
          Veggies: document.getElementById("wb-veggies").checked ? 1 : 0,
        };

        const saveMySQL = document.getElementById("wb-save-mysql");
        const userIdInput = document.getElementById("wb-userid");

        if (submitBtn) {
          submitBtn.disabled = true;
          submitBtn.textContent = "Menjalankan Model...";
        }
        if (errEl) {
          errEl.classList.add("is-hidden");
          errEl.textContent = "";
        }

        try {
          const res = await fetchJson(urls.workbench, {
            method: "POST",
            headers: {
              "Content-Type": "application/json",
              "X-CSRF-Token": csrfToken,
            },
            body: JSON.stringify({
              features: features,
              save_to_screening: Boolean(saveMySQL && saveMySQL.checked && !saveMySQL.disabled),
              user_id: Number((userIdInput && userIdInput.value) || 1),
            }),
          });

          const d = res.data;
          if (emptyEl) emptyEl.classList.add("is-hidden");
          if (bodyEl) bodyEl.classList.remove("is-hidden");

          const lblEl = document.getElementById("wb-res-label");
          const scoreEl = document.getElementById("wb-res-score");
          if (lblEl) {
            lblEl.textContent = "Risiko " + d.risk_label;
            lblEl.className = "wb-risk-label is-" + String(d.risk_label || "").toLowerCase();
          }
          if (scoreEl) {
            scoreEl.textContent =
              d.risk_percent !== null && d.risk_percent !== undefined
                ? Number(d.risk_percent).toFixed(2) + "%"
                : "Kelas " + d.risk_label;
          }

          document.getElementById("wb-res-version").textContent = d.model_version || "-";
          document.getElementById("wb-res-latency").textContent = Number(d.latency_ms || 0).toFixed(2) + " ms";
          document.getElementById("wb-res-bmi").textContent = d.bmi + " (" + d.bmi_category + ")";
          document.getElementById("wb-res-sync").textContent =
            d.mysql_sync_note || "Terekam di prediction_logs (#" + d.log_id + ")";

          const recsEl = document.getElementById("wb-res-recs");
          if (recsEl) {
            recsEl.innerHTML = (d.recommendations || [])
              .map(function (r) {
                return (
                  "<li><strong>" +
                  escHtml(r.category) +
                  ": " +
                  escHtml(r.title) +
                  "</strong><span>" +
                  escHtml(r.description) +
                  "</span></li>"
                );
              })
              .join("");
          }

          if (d.overview) renderOverview(d.overview);
          loadTelemetry();
          loadAudit();
        } catch (err) {
          if (errEl) {
            errEl.className = "wb-error-state state-banner is-error";
            errEl.textContent = err.message;
          }
        } finally {
          if (submitBtn) {
            submitBtn.disabled = false;
            submitBtn.textContent = "Jalankan Inferensi Klinis";
          }
        }
      });
    }

    // ---- 6. Model Registry Live Switch ----

    const modelsTbody = document.getElementById("models-tbody");
    if (modelsTbody) {
      modelsTbody.addEventListener("click", async function (e) {
        const btn = e.target.closest(".activate-model-btn");
        if (!btn) return;
        const version = btn.getAttribute("data-version");
        const feedback = document.getElementById("model-switch-feedback");
        if (!version) return;

        btn.disabled = true;
        btn.textContent = "Mengaktifkan...";
        setBanner(feedback, "loading", "Memuat ulang artefak model " + version + "...");

        try {
          const res = await fetchJson("/admin/api/models/" + encodeURIComponent(version) + "/activate", {
            method: "POST",
            headers: {
              "Content-Type": "application/json",
              "X-CSRF-Token": csrfToken,
            },
            body: JSON.stringify({}),
          });
          setBanner(feedback, "success", res.message || "Model berhasil diaktifkan.");
          if (res.data && res.data.overview) renderOverview(res.data.overview);
          loadAudit();
        } catch (err) {
          setBanner(feedback, "error", "Gagal mengaktifkan model: " + err.message);
          btn.disabled = false;
          btn.textContent = "Aktifkan Model";
        }
      });
    }

    // ---- 7. Filters & Global Refresh ----

    const refreshAllBtn = document.getElementById("refresh-all-btn");
    if (refreshAllBtn) {
      refreshAllBtn.addEventListener("click", async function () {
        refreshAllBtn.disabled = true;
        refreshAllBtn.textContent = "Memuat...";
        try {
          await Promise.all([loadOverview(), loadTelemetry(), loadAudit(), loadDatasets()]);
        } finally {
          refreshAllBtn.disabled = false;
          refreshAllBtn.textContent = "Muat Ulang Data";
        }
      });
    }

    const telReload = document.getElementById("telemetry-reload-btn");
    const telSearch = document.getElementById("filter-telemetry-search");
    const telLabel = document.getElementById("filter-telemetry-label");
    const telSource = document.getElementById("filter-telemetry-source");

    if (telReload) telReload.addEventListener("click", loadTelemetry);
    if (telLabel) telLabel.addEventListener("change", loadTelemetry);
    if (telSource) telSource.addEventListener("change", loadTelemetry);
    if (telSearch) {
      let debounceTimer = null;
      telSearch.addEventListener("input", function () {
        clearTimeout(debounceTimer);
        debounceTimer = setTimeout(loadTelemetry, 280);
      });
    }

    const auditReload = document.getElementById("audit-reload-btn");
    const auditAdmin = document.getElementById("filter-audit-admin");
    const auditAction = document.getElementById("filter-audit-action");
    if (auditReload) auditReload.addEventListener("click", loadAudit);
    if (auditAdmin) auditAdmin.addEventListener("change", loadAudit);
    if (auditAction) auditAction.addEventListener("change", loadAudit);

    // ---- 8. Dataset Manager Upload ----

    const csvInput = document.getElementById("csv_file");
    const selectedFileEl = document.getElementById("selected-file");
    if (csvInput && selectedFileEl) {
      csvInput.addEventListener("change", function () {
        const file = csvInput.files && csvInput.files[0];
        if (!file) {
          selectedFileEl.textContent = "Belum ada berkas dipilih";
          return;
        }
        const sizeKb = (file.size / 1024).toFixed(1);
        selectedFileEl.textContent = "Dipilih: " + file.name + " (" + sizeKb + " KB)";
      });
    }

    const datasetForm = document.getElementById("dataset-upload-form");
    if (datasetForm) {
      datasetForm.addEventListener("submit", async function (e) {
        e.preventDefault();
        const feedback = document.getElementById("dataset-feedback");
        const submitBtn = document.getElementById("dataset-submit-btn");
        const reportBox = document.getElementById("dataset-latest-result");

        if (!csvInput || !csvInput.files || !csvInput.files.length) {
          setBanner(feedback, "warn", "Pilih berkas CSV terlebih dahulu.");
          return;
        }

        const formData = new FormData(datasetForm);
        if (submitBtn) {
          submitBtn.disabled = true;
          submitBtn.textContent = "Memproses CSV...";
        }
        setBanner(feedback, "loading", "Menjalankan validasi dan inferensi batch CSV...");

        try {
          const res = await fetch(urls.datasetsProcess, {
            method: "POST",
            headers: {
              "X-Requested-With": "fetch",
              "X-CSRF-Token": csrfToken,
              Accept: "application/json",
            },
            body: formData,
          });
          const body = await res.json();
          if (!res.ok || !body.success) {
            throw new Error((body.error && body.error.message) || "Gagal memproses CSV.");
          }
          const b = body.data.batch;
          setBanner(
            feedback,
            "success",
            "Selesai memproses " + b.filename + " dalam " + Number(b.duration_ms || 0).toFixed(1) + " ms."
          );
          if (reportBox) {
            reportBox.classList.remove("is-hidden");
            reportBox.innerHTML =
              '<div class="batch-report-head">' +
              "<div><h4>Hasil Pengolahan Terbaru: " +
              escHtml(b.filename) +
              '</h4><p class="small muted tabular">Total ' +
              escHtml(b.total_rows) +
              " baris | Valid " +
              escHtml(b.valid_count) +
              " | Tidak Valid " +
              escHtml(b.invalid_count) +
              " | Tersimpan DB " +
              escHtml(b.saved_to_db_count) +
              "</p></div>" +
              '<a href="' +
              escHtml(b.download_url) +
              '" class="btn btn-primary btn-sm">Unduh CSV Hasil</a>' +
              "</div>";
          }
          if (body.data.overview) renderOverview(body.data.overview);
          if (body.data.datasets) renderDatasetsTable(body.data.datasets);
          loadAudit();
        } catch (err) {
          setBanner(feedback, "error", err.message);
        } finally {
          if (submitBtn) {
            submitBtn.disabled = false;
            submitBtn.textContent = "Proses & Analisis CSV";
          }
        }
      });
    }

    // ---- 9. Modal Ubah Kata Sandi (Escape close & focus return per R-32) ----

    const pwdModal = document.getElementById("password-modal");
    const openPwdBtn = document.getElementById("open-password-modal-btn");
    const closePwdBtn = document.getElementById("close-password-modal-btn");
    const cancelPwdBtn = document.getElementById("cancel-password-modal-btn");
    const pwdForm = document.getElementById("password-change-form");
    const pwdFeedback = document.getElementById("password-feedback");

    function openPasswordModal() {
      if (!pwdModal) return;
      pwdModal.classList.remove("is-hidden");
      setBanner(pwdFeedback, "", "");
      const firstInput = document.getElementById("pwd-current");
      if (firstInput) firstInput.focus();
    }

    function closePasswordModal() {
      if (!pwdModal) return;
      pwdModal.classList.add("is-hidden");
      if (pwdForm) pwdForm.reset();
      if (openPwdBtn) openPwdBtn.focus();
    }

    if (openPwdBtn) openPwdBtn.addEventListener("click", openPasswordModal);
    if (closePwdBtn) closePwdBtn.addEventListener("click", closePasswordModal);
    if (cancelPwdBtn) cancelPwdBtn.addEventListener("click", closePasswordModal);

    if (pwdModal) {
      pwdModal.addEventListener("click", function (e) {
        if (e.target === pwdModal) closePasswordModal();
      });
    }

    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape" && pwdModal && !pwdModal.classList.contains("is-hidden")) {
        closePasswordModal();
      }
    });

    if (pwdForm) {
      pwdForm.addEventListener("submit", async function (e) {
        e.preventDefault();
        const saveBtn = document.getElementById("save-password-btn");
        const currentPassword = document.getElementById("pwd-current").value;
        const newPassword = document.getElementById("pwd-new").value;
        const confirmPassword = document.getElementById("pwd-confirm").value;

        if (saveBtn) {
          saveBtn.disabled = true;
          saveBtn.textContent = "Menyimpan...";
        }
        setBanner(pwdFeedback, "loading", "Memperbarui kata sandi...");

        try {
          const res = await fetchJson(urls.password, {
            method: "POST",
            headers: {
              "Content-Type": "application/json",
              "X-CSRF-Token": csrfToken,
            },
            body: JSON.stringify({
              current_password: currentPassword,
              new_password: newPassword,
              confirm_password: confirmPassword,
            }),
          });
          setBanner(pwdFeedback, "success", res.message || "Kata sandi berhasil diperbarui.");
          pwdForm.reset();
          loadAudit();
        } catch (err) {
          setBanner(pwdFeedback, "error", err.message);
        } finally {
          if (saveBtn) {
            saveBtn.disabled = false;
            saveBtn.textContent = "Simpan Kata Sandi Baru";
          }
        }
      });
    }

    // Render awal dari payload SSR
    if (overviewState) {
      renderOverview(overviewState);
    }
  });
})();
