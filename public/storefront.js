(() => {
  const NOTICE_ID = "jumpseller-app-example-notice";
  const DISMISSED_KEY = "jumpseller-app-example:notice-dismissed";

  console.info("[Jumpseller app] storefront.js is running on this page.");

  const dismissed = () => {
    try {
      return sessionStorage.getItem(DISMISSED_KEY) === "1";
    } catch {
      return false;
    }
  };

  const rememberDismissal = () => {
    try {
      sessionStorage.setItem(DISMISSED_KEY, "1");
    } catch {}
  };

  const showNotice = () => {
    if (dismissed() || !document.body || document.getElementById(NOTICE_ID)) return;

    const notice = document.createElement("div");
    notice.id = NOTICE_ID;
    notice.setAttribute("role", "status");
    Object.assign(notice.style, {
      position: "fixed",
      left: "16px",
      bottom: "16px",
      zIndex: "2147483000",
      display: "flex",
      alignItems: "center",
      gap: "12px",
      maxWidth: "calc(100% - 32px)",
      padding: "10px 12px 10px 16px",
      borderRadius: "8px",
      background: "#1f2937",
      color: "#ffffff",
      font: "14px/1.4 system-ui, sans-serif",
      boxShadow: "0 4px 12px rgba(0, 0, 0, 0.2)",
    });

    const message = document.createElement("span");
    message.textContent = "Example notice from a Jumpseller app.";

    const close = document.createElement("button");
    close.type = "button";
    close.textContent = "×";
    close.setAttribute("aria-label", "Dismiss");
    Object.assign(close.style, {
      border: "0",
      background: "transparent",
      color: "inherit",
      font: "inherit",
      fontSize: "18px",
      lineHeight: "1",
      cursor: "pointer",
      padding: "0 4px",
    });
    close.addEventListener("click", () => {
      rememberDismissal();
      notice.remove();
    });

    notice.append(message, close);
    document.body.append(notice);
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", showNotice);
  } else {
    showNotice();
  }
})();
