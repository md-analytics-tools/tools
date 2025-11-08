#!/usr/bin/env bash
set -euo pipefail

# ◼︎ CONFIGURATION
JOTFORM_URL='https://hipaa.jotform.com/form/251305644776158'
#JOTFORM_URL='https://form.jotform.com/251305644776158'
FORM_SOURCE_FILE="form-contact.html"
FORM_OUTPUT_FILE="form-contact-with-script.html"

# ─── JotForm download artifact ───────────────────────────
curl -Ls "$JOTFORM_URL" > "$FORM_SOURCE_FILE"

# ─── Build the mdtools insertion block ────────────────────
INSERT_FILE="$(mktemp)"
cat << 'EOF' > "$INSERT_FILE"
<!-- 🧩 auto-inserted mdtools block -->
<script>
  /* Shared namespace for debugging (optional) */
  window.selectedAppointment = '';
  window.selectedSlotData = null;

  /* Small helpers */
  function setFieldValueByIdOrName(primaryId, value) {
    if (value === undefined || value === null) return;
    // Try given id as-is
    let el = document.getElementById(primaryId);
    // If the id was provided as "input125" but the actual id is "input_125", try the underscore variant
    if (!el && /^input\d+$/.test(primaryId)) {
      const withUnderscore = primaryId.replace(/^input(\d+)$/, 'input_$1');
      el = document.getElementById(withUnderscore);
    }
    // Fallback to name (e.g., q125_*), useful if Jotform mutates ids
    if (!el) {
      const m = primaryId.match(/^input_?(\d+)$/);
      if (m) {
        const qn = 'q' + m[1] + '_';
        el = document.querySelector(`[name^="${qn}"]`);
      }
    }
    if (!el) return;

    // Normalize booleans to strings for text inputs
    const v = (typeof value === 'boolean') ? String(value) : String(value);

    el.value = v;
    ['input','change','blur'].forEach(ev => el.dispatchEvent(new Event(ev, { bubbles:true })));
  }

  function setJSONIntoField(primaryId, obj) {
    if (!obj) return;
    let el = document.getElementById(primaryId) ||
             document.querySelector(`[name^="q${(primaryId.match(/\d+/)||[])[0]}_"]`);
    if (!el) return;
    try {
      el.value = JSON.stringify(obj);
    } catch {
      // minimal fallback
      el.value = String(obj);
    }
    ['input','change','blur'].forEach(ev => el.dispatchEvent(new Event(ev, { bubbles:true })));
  }

  /* ───── slot listener ────────────────────────── */
  (function () {
    const APPT_FIELD_ID = 'input_101';   // appointment time (unchanged)
    const SLOTDATA_JSON_ID = 'input_129';// full slotData JSON (unchanged)

    // Map of slotData keys → Jotform input ids you provided
    // NOTE: 'input125' intentionally without underscore to match your note; code tolerates either.
    const FIELD_MAP = {
      facility_id:            'input125',
      facility_description:   'input_128',
      facility_address:       'input_130',
      provider_id:            'input_126',
      provider:               'input_132',
      resource_id:            'input_127',
      resource_description:   'input_117',
      team_appointment:       'input_118',
      team_appointment_slots: 'input_124', // may be missing; that's OK
      specialty:              'input_116',
      appointment_type:       'input_131',
      file_upload_bool:       'input_120',
      time_to_appt:           'input_139',
    };

    window.addEventListener('message', (evt) => {
      // ---- 1) Appointment time (keep behavior exactly as before) ----
      let slotText = null;
      if (evt?.data?.type === 'appointmentSelected' && evt.data.data) {
        slotText = evt.data.data.label ?? evt.data.data.start;
      } else if (evt?.data?.type === 'debugFill') {
        slotText = evt.data.slot;
      } else if (evt?.data?.type === 'continueToForm') {
        slotText = evt?.data?.appointment || slotText;
      }
      if (slotText) {
        const el = document.getElementById(APPT_FIELD_ID);
        if (el) {
          el.value = slotText;
          ['input','change','blur'].forEach(ev =>
            el.dispatchEvent(new Event(ev, { bubbles:true })));
        }
        window.selectedAppointment = slotText;
      // --- Calculate time difference (hours) and populate #input_139 ---
      try {
        const apptField = document.getElementById(APPT_FIELD_ID);
        const apptValue = apptField?.value?.trim();
        if (apptValue) {
          const apptTime = new Date(apptValue);
          if (!isNaN(apptTime)) {
            const now = new Date();
            const diffMs = apptTime - now; // milliseconds
            const diffHours = diffMs / (1000 * 60 * 60); // convert to hours
            const formattedDiff = diffHours.toFixed(2);
            const timeToApptField = document.getElementById('input_139');
            if (timeToApptField) {
              timeToApptField.value = formattedDiff;
              ['input','change','blur'].forEach(ev =>
                timeToApptField.dispatchEvent(new Event(ev, { bubbles: true }))
              );
            }
          }
        }
      } catch (err) {
        console.warn("mdtools: could not calculate time_to_appt:", err);
      }

      }

      // ---- 2) slotData capture (tolerant of both message shapes) ----
      const slotDataObj =
        (evt && evt.data && evt.data.slotData)   // continueToForm (preferred)
        ?? (evt && evt.data && evt.data.data)    // appointmentSelected (fallback)
        ?? null;

      if (slotDataObj) {
        // Always store full JSON into #input_129 (unchanged behavior)
        setJSONIntoField(SLOTDATA_JSON_ID, slotDataObj);

        // NEW: populate individual Jotform fields from slotData
        try {
          // Straight mappings
          setFieldValueByIdOrName(FIELD_MAP.facility_id,          slotDataObj.facility_id);
          setFieldValueByIdOrName(FIELD_MAP.facility_description, slotDataObj.facility_description);
          setFieldValueByIdOrName(FIELD_MAP.facility_address, slotDataObj.facility_address);
          setFieldValueByIdOrName(FIELD_MAP.provider_id,          slotDataObj.provider_id);
          setFieldValueByIdOrName(FIELD_MAP.provider,             slotDataObj.provider);
          setFieldValueByIdOrName(FIELD_MAP.resource_id,          slotDataObj.resource_id);
          setFieldValueByIdOrName(FIELD_MAP.resource_description, slotDataObj.resource_description);
          setFieldValueByIdOrName(FIELD_MAP.team_appointment,     slotDataObj.team_appointment);
          setFieldValueByIdOrName(FIELD_MAP.specialty,            slotDataObj.specialty);
          setFieldValueByIdOrName(FIELD_MAP.appointment_type,     slotDataObj.appointment_type);
          setFieldValueByIdOrName(FIELD_MAP.file_upload_bool,     slotDataObj.file_upload_bool);


          // Optional array/object: team_appointment_slots may be absent
          if (Object.prototype.hasOwnProperty.call(slotDataObj, 'team_appointment_slots')) {
            setJSONIntoField(FIELD_MAP.team_appointment_slots, slotDataObj.team_appointment_slots);
          }
        } catch (e) {
          // Non-fatal; keep going
          console.warn('mdtools: error while mapping slotData to fields:', e);
        }

        window.selectedSlotData = slotDataObj; // debug view
      }
    }, false);
  })();

  /* jotform → parent bridge (unchanged) */
  function testSubmitFunction () {
    const emojiRE = /(👂🏻|👃🏻|🗣️)/gu;
    const serviceLine = document.getElementById('input_6')?.value || '';
    const serviceLineCleaned = serviceLine.replace(emojiRE, '').trim();
    const appointmentDateTime = String(
      document.getElementById('input_101')?.value ||
      window.selectedAppointment || ''
    );

    const data = {
      location:              document.getElementById('input_89')?.value || '',
      provider:              document.getElementById('input_90')?.value || '',
      appointment_date_time: appointmentDateTime,
      serviceLine:           serviceLineCleaned,
      condition:             document.getElementById('input_48')?.value || '',
      urgent:                document.getElementById('input_58')?.value || '',
      extra_services:        document.getElementById('input_57')?.value || '',
      unsecure_text_ok:      document.getElementById('input_84')?.value || '',
      insurance:             document.getElementById('input_16')?.value || '',
      otherInsurances:       document.getElementById('input_26')?.value || '',
      email:                 document.getElementById('input_1') ?.value || '',
      phone_number:          (document.getElementById('input_11')?.value || '').replace(/\D/g,''),
      newsletter:            document.getElementById('input_5_0')?.checked || false
    };

    window.parent.postMessage({ type: 'jotformSubmission', data }, '*');
    return true;
  }
</script>
<!-- /🧩 mdtools block -->
EOF

# ─── Inject the Typekit <link> into <head> and mdtools block before </body> ─────────
awk '
  /<head>/ {
    print
    print "  <link rel=\"stylesheet\" href=\"https://use.typekit.net/tvp8kst.css\">"
    next
  }
  /<\/body>/ {
    # insert mdtools block right before the closing body tag
    while ((getline line < "'"$INSERT_FILE"'") > 0) print line
    print
    next
  }
  { print }
' "$FORM_SOURCE_FILE" > "$FORM_OUTPUT_FILE"

# ─── Insert icon snippet after mdtools marker ───────────────
ICON_SNIPPET_FILE="$(mktemp)"
cat << 'EOF_ICON' > "$ICON_SNIPPET_FILE"
<script>
// Add exclamation icon to specified text boxes; runs once per element
(function() {
  const ids = [
    "text_42","text_74","text_46","text_22","text_75",
    "text_52","text_56","text_76","text_81","text_29"
  ];
  ids.forEach(id => {
    const el = document.getElementById(id);
    if (!el) return;
    if (el.dataset.iconized === "1") return; // idempotency guard

    const wrapper = document.createElement("div");
    wrapper.style.display = "inline-flex";
    wrapper.style.alignItems = "center"; // vertical centering
    wrapper.style.gap = "8px";

    const img = document.createElement("img");
    img.src = "icon-bubble-exclamation-red.png";
    img.alt = "";
    img.style.width = "32px";
    img.style.height = "auto";

    const textContainer = document.createElement("div");
    while (el.firstChild) textContainer.appendChild(el.firstChild);

    wrapper.appendChild(img);
    wrapper.appendChild(textContainer);
    el.appendChild(wrapper);
    el.dataset.iconized = "1";
  });
})();
</script>
EOF_ICON

# Insert right AFTER the mdtools closing marker line
sed "/<!-- \/🧩 mdtools block -->/r $ICON_SNIPPET_FILE" "$FORM_OUTPUT_FILE" > "${FORM_OUTPUT_FILE}.tmp"
mv "${FORM_OUTPUT_FILE}.tmp" "$FORM_OUTPUT_FILE"
rm -f "$ICON_SNIPPET_FILE"

# ─── Cleanup ────────────────────────────────────────────────────────────────
rm -f "$FORM_SOURCE_FILE"      # remove intermediate download
rm         "$INSERT_FILE"      # remove mdtools temp file

if [ ! -s "$FORM_OUTPUT_FILE" ]; then
  echo "❌ ERROR: Output file '$FORM_OUTPUT_FILE' is empty. Injection failed."
  exit 1
fi

# ─── (Optional) Upload to GCS ───────────────────────────────────────────────
# gsutil cp "$FORM_OUTPUT_FILE" gs://ga2mxp-static-cdn/form-contact-with-script.html
# echo "✅ Uploaded to https://storage.googleapis.com/ga2mxp-static-cdn/form-contact-with-script.html"
