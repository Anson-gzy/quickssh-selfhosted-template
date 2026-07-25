const copyStatus = document.querySelector("[data-copy-status]");
const copyButtons = document.querySelectorAll("[data-copy-target]");
const defaultStatus = copyStatus ? copyStatus.textContent.trim() : "";
const releaseVersion = "2026-04-12-d47b4d4";
const macReleaseSha256 = "06323ebcd27ed8e1d7bf02ff0046227b7bdcb0aeb269d92d39a102b55de46b3b";

function siteOrigin() {
  if (window.location.origin && window.location.origin !== "null") {
    return window.location.origin;
  }
  return "https://YOUR_DOMAIN_HERE";
}

function releaseBase(origin) {
  return `${origin}/download/releases/${releaseVersion}`;
}

function commandMap(origin) {
  const releaseOrigin = releaseBase(origin);
  const macDownloadPath = `${releaseOrigin}/one_click_ssh_mac.command`;
  const windowsDownloadPath = `${releaseOrigin}/one_click_ssh.bat`;
  return {
    "cmd-mac-versioned-download": `curl -fL ${macDownloadPath} -o ~/Downloads/QuickSSH-${releaseVersion}.command`,
    "cmd-win-versioned-download": `powershell -NoProfile -Command "Invoke-WebRequest '${windowsDownloadPath}' -UseBasicParsing -OutFile \\\"$env:USERPROFILE\\\\Downloads\\\\QuickSSH-${releaseVersion}.bat\\\""`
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

  const versionNodes = document.querySelectorAll("[data-release-version]");
  versionNodes.forEach((node) => {
    node.textContent = releaseVersion;
  });

  const macShaNodes = document.querySelectorAll("[data-mac-release-sha]");
  macShaNodes.forEach((node) => {
    node.textContent = macReleaseSha256;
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
