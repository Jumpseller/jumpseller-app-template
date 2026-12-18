import { useEffect, useRef, useState } from "react";
import { Check, Copy, X } from "lucide-react";
import { Button } from "@jumpseller/admin-ui/button";

function copyWithCopyEvent(text) {
  let copied = false;
  const putText = (event) => {
    event.clipboardData.setData("text/plain", text);
    event.preventDefault();
    copied = true;
  };
  document.addEventListener("copy", putText, { once: true });
  document.execCommand("copy");
  document.removeEventListener("copy", putText);
  if (!copied) throw new Error("The browser refused to copy.");
}

async function copyText(text) {
  try {
    await navigator.clipboard.writeText(text);
  } catch {
    copyWithCopyEvent(text);
  }
}

const LABELS = { idle: "Copy to clipboard", copied: "Copied", failed: "Copying failed" };

export default function CopyButton({ text, className }) {
  const [state, setState] = useState("idle");
  const resetTimer = useRef(null);

  useEffect(() => () => clearTimeout(resetTimer.current), []);

  const copy = async () => {
    clearTimeout(resetTimer.current);
    try {
      await copyText(text);
      setState("copied");
    } catch {
      setState("failed");
    }
    clearTimeout(resetTimer.current);
    resetTimer.current = setTimeout(() => setState("idle"), 2000);
  };

  return (
    <Button
      type="button"
      variant="ghost"
      size="sm"
      className={className}
      onClick={copy}
      aria-label={LABELS[state]}
      title={LABELS[state]}
    >
      {state === "copied" && <Check aria-hidden="true" />}
      {state === "failed" && <X aria-hidden="true" />}
      {state === "idle" && <Copy aria-hidden="true" />}
    </Button>
  );
}
