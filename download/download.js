const copyStatus = document.querySelector("[data-copy-status]");
const copyButtons = document.querySelectorAll("[data-copy-target]");
const defaultStatus = copyStatus ? copyStatus.textContent.trim() : "";

function siteOrigin() {
  if (window.location.origin && window.location.origin !== "null") {
    return window.location.origin;
  }
  return "https://YOUR_DOMAIN_HERE";
}

function commandMap(origin) {
  return {
    "cmd-mac-bootstrap": `tmp=$(mktemp -t one_click_ssh_mac) && curl -fsSL ${origin}/download/one_click_ssh_mac.command -o "$tmp" && chmod +x "$tmp" && "$tmp"; rm -f "$tmp"`,
    "cmd-win-bootstrap": `powershell -NoProfile -ExecutionPolicy Bypass -Command "$tmp = Join-Path $env:TEMP 'one_click_ssh.bat'; try { Invoke-WebRequest '${origin}/download/one_click_ssh.bat' -UseBasicParsing -OutFile $tmp; & $tmp } finally { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }"`,
  };
}

function hydrateCommands() {
  const commands = commandMap(siteOrigin());
  Object.entries(commands).forEach(([id, text]) => {
    const node = document.getElementById(id);
    if (node) {
      node.textContent = text;
    }
  });
}

function fallbackCopy(text) {
  const textarea = document.createElement("textarea");
  textarea.value = text;
  textarea.setAttribute("readonly", "");
  textarea.style.position = "absolute";
  textarea.style.left = "-9999px";
  document.body.appendChild(textarea);
  textarea.select();
  document.execCommand("copy");
  textarea.remove();
}

async function writeToClipboard(text) {
  if (navigator.clipboard && window.isSecureContext) {
    await navigator.clipboard.writeText(text);
    return;
  }

  fallbackCopy(text);
}

function setStatus(message) {
  if (!copyStatus) return;
  copyStatus.textContent = message;
}

hydrateCommands();

copyButtons.forEach((button) => {
  const originalLabel = button.textContent.trim();

  button.addEventListener("click", async () => {
    const targetId = button.getAttribute("data-copy-target");
    const source = targetId ? document.getElementById(targetId) : null;
    const text = source ? source.textContent.trim() : "";

    if (!text) {
      setStatus("没有找到可复制的命令。");
      return;
    }

    try {
      await writeToClipboard(text);
      button.textContent = "已复制";
      setStatus("命令已复制，现在可以直接粘贴到终端。");

      window.setTimeout(() => {
        button.textContent = originalLabel;
        setStatus(defaultStatus);
      }, 1800);
    } catch (error) {
      setStatus("复制失败了，请手动选中命令复制。");
    }
  });
});
