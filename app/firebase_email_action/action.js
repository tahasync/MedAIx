import { initializeApp } from "https://www.gstatic.com/firebasejs/12.6.0/firebase-app.js";
import { applyActionCode, getAuth } from "https://www.gstatic.com/firebasejs/12.6.0/firebase-auth.js";

const params = new URLSearchParams(window.location.search);
const mode = params.get("mode");
const actionCode = params.get("oobCode");
const apiKey = params.get("apiKey");
const message = document.querySelector("#message");
const verifyButton = document.querySelector("#verify");

function showError(text) {
  message.textContent = text;
  message.classList.add("error");
}

if (mode !== "verifyEmail" || !actionCode || !apiKey) {
  verifyButton.hidden = true;
  showError("This verification link is incomplete or is not for MedAIx.");
} else {
  const app = initializeApp({
    apiKey,
    authDomain: "tahasyncmedaix.firebaseapp.com",
    projectId: "tahasyncmedaix",
  });
  const auth = getAuth(app);

  // Do not apply the one-time code on page load. Email security scanners often
  // prefetch links; requiring a real user click prevents them consuming it.
  verifyButton.addEventListener("click", async () => {
    verifyButton.disabled = true;
    message.textContent = "Verifying your email…";
    try {
      await applyActionCode(auth, actionCode);
      verifyButton.hidden = true;
      message.textContent = "Your email is verified. Return to MedAIx and sign in.";
      message.classList.add("success");
    } catch (error) {
      verifyButton.disabled = false;
      if (error?.code === "auth/expired-action-code" || error?.code === "auth/invalid-action-code") {
        showError("This link has expired or was already used. Request a fresh verification email in MedAIx.");
      } else {
        showError("We could not verify this email. Check your connection and try again.");
      }
    }
  });
}
