#!/usr/bin/env bash
set -euo pipefail

# ◼︎ CONFIGURATION
# JOTFORM_URL='https://hipaa.jotform.com/251305644776158'
JOTFORM_URL='https://form.jotform.com/251305644776158'
FORM_SOURCE_FILE="form-contact.html"
FORM_OUTPUT_FILE="form-contact-with-script.html"

# ─── JotForm download artifact ───────────────────────────
curl -Ls "$JOTFORM_URL" > "$FORM_SOURCE_FILE"

# ─── Build the mdtools insertion block ────────────────────
INSERT_FILE="$(mktemp)"
cat << 'EOF' > "$INSERT_FILE"
<!-- 🧩 auto-inserted mdtools block -->
<script>
  /* make a shared namespace on window */
  window.selectedAppointment = '';

  /* ───── slot listener ────────────────────────── */
  (function () {
    const FIELD_ID = 'input_101';

    window.addEventListener('message', (evt) => {
      let slotText = null;
      if (evt?.data?.type === 'appointmentSelected' && evt.data.data) {
        slotText = evt.data.data.label ?? evt.data.data.start;
      } else if (evt?.data?.type === 'debugFill') {
        slotText = evt.data.slot;
      }
      if (!slotText) return;

      /* 1️⃣  update the hidden field */
      const el = document.getElementById(FIELD_ID);
      if (el) {
        el.value = slotText;
        ['input','change','blur'].forEach(ev =>
          el.dispatchEvent(new Event(ev, { bubbles:true })));
      }

      /* 2️⃣  keep an extra copy for testSubmitFunction() */
      window.selectedAppointment = slotText;
    }, false);
  })();

  /* jotform → parent bridge */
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

# # ─── Auto Git Commit Block ───────────────────────────────────────────────────
# TARGET_DIR="/Users/cvruffin/Library/Mobile Documents/com~apple~CloudDocs/CRMD PLLC /Code/md-tools/public"
# FILENAME="deploy-form-contact4-with-block-v2.sh"

# cp "$0" "$TARGET_DIR/$FILENAME"
# echo "✅ File copied to $TARGET_DIR/$FILENAME"

# cd "/Users/cvruffin/Library/Mobile Documents/com~apple~CloudDocs/CRMD PLLC /Code/md-tools" || exit 1
# read -rp "Enter commit message: " COMMIT_MSG
# git add "public/$FILENAME"
# git commit -m "$COMMIT_MSG"
# git push

