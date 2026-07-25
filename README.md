# QuickSSH Download

[中文说明](#中文说明) | [English](#english)

## English

### What this repository is

This repository contains the QuickSSH download page and helper scripts.

The macOS helper is wired to the built-in QuickSSH server (`eekqabw.cn`) with the low-privilege `pair` account. Remote mode first asks for the user's 5-digit ConneX member code and verifies it with the ConneX server; after Pro access is confirmed, the built-in bridge connects without a bridge password prompt.

### What is included

- `download/index.html`
  The public download page.
- `download/download.js`
  Generates bootstrap commands from the current site origin, so users copy commands from **your** domain after deployment.
- `download/styles.css`
  Page styles.
- `download/one_click_ssh_mac.command`
  The macOS helper with local pairing, remote pairing, receive mode, and local `quick ssh` installation.
- `download/one_click_ssh.bat`
  A generic Windows helper that asks the user for their own bridge details.
- `deploy/nginx-site.conf.example`
  An example Nginx site config for `/download/` and `/pairing/`.

### Current macOS server configuration

`download/one_click_ssh_mac.command` is configured like this:

- `PAIR_SERVICE_HOST`: built-in QuickSSH server
- `PAIR_SERVICE_USER`: restricted pairing account
- `PAIR_SERVICE_PASSWORD`: built-in pairing credential used by the helper
- `DEFAULT_BRIDGE_HOST`: built-in QuickSSH server
- `DEFAULT_BRIDGE_USER`: restricted pairing account
- `DEFAULT_BRIDGE_SSH_PORT`: `22`
- `DEFAULT_BRIDGE_PASSWORD`: built-in bridge credential used by the helper after member-code verification
- `QUICKSSH_MEMBERSHIP_API`: ConneX endpoint used to verify the 5-digit member code
- `PAIR_WEB_BASE`: public `/pairing` URL

Remote mode only unlocks after the ConneX server confirms the member code belongs to a Pro account.

### Remote mode options

The mac helper keeps two remote paths:

- `Use built-in server (no bridge password prompt)`
  Uses your configured `DEFAULT_BRIDGE_HOST`, `DEFAULT_BRIDGE_USER`, and `DEFAULT_BRIDGE_SSH_PORT` after the 5-digit ConneX member code passes Pro verification.
- `Enter another bridge server`
  Prompts for host, user, port, and password for a one-off bridge.

### How the first download command works

`download/download.js` builds the bootstrap commands from `window.location.origin`, so:

- if you deploy the site at `https://your-domain.example/download/`
- the copied command will automatically download from `https://your-domain.example/...`

That means the initial bootstrap download runs through the domain where you deploy this page.

### How to deploy or retarget the server

1. Upload the contents of `download/` to a public web root such as:
   `/var/www/quickssh/download/`
2. Create a public pairing directory, for example:
   `/home/quickssh/pairing-public/`
3. Configure your web server so:
   - `/download/` serves the static files in `download/`
   - `/pairing/` serves the files from `pairing-public/`
4. Configure the SSH account referenced by `PAIR_SERVICE_*` so it can upload/delete JSON files in `pairing-public/`
5. Reload Nginx
6. Open your deployed page and copy the bootstrap command from there

An Nginx example is provided in:

- `deploy/nginx-site.conf.example`

### Suggested server-side pairing account design

Use a low-privilege account instead of a general admin account.

For example:

- pairing record account:
  can upload/delete JSON files in `pairing-public/`
- default bridge account:
  can accept SSH and reverse tunnels for the remote pairing flow

They can be the same account, but keeping them separate is safer if you want stricter isolation.

### Typical deployment checklist

1. Confirm the built-in server values in `download/one_click_ssh_mac.command`, or update them if you are retargeting the helper.
2. Review `download/index.html` copy if you want your own product wording
3. Upload `download/`
4. Configure `/pairing/`
5. Test:
   - `https://your-domain.example/download/`
   - `https://your-domain.example/download/one_click_ssh_mac.command`
   - `https://your-domain.example/download/one_click_ssh.bat`
6. Run the copied mac bootstrap command
7. Confirm the first run installs `quick ssh`
8. Confirm `quick ssh` works in a new terminal session

### Notes

- The mac helper still needs network access when it actually uses pairing or reverse tunnels.
- The Windows helper is intentionally generic and expects the user to enter their own bridge information.
- Remote QuickSSH is gated by the 5-digit ConneX member code. The built-in bridge no longer asks users to type the bridge password.

---

## 中文说明

### 这个仓库是什么

这是 QuickSSH 下载页和 helper 脚本仓库。

macOS helper 已接入内置 QuickSSH 服务器（`eekqabw.cn`）和低权限 `pair` 账号。远程模式会先要求输入 5 位 ConneX 会员代码，并连接 ConneX 服务器校验；确认是 Pro 后，内置 bridge 会直接连接，不再让用户输入 bridge 密码。

### 仓库里有什么

- `download/index.html`
  对外的下载页
- `download/download.js`
  会根据当前站点域名动态生成启动命令，所以部署后用户复制到的是你自己的域名
- `download/styles.css`
  页面样式
- `download/one_click_ssh_mac.command`
  macOS helper，包含本地配对、远程配对、接收模式，以及本地 `quick ssh` 安装逻辑
- `download/one_click_ssh.bat`
  通用 Windows helper，默认让用户自己输入 bridge 信息
- `deploy/nginx-site.conf.example`
  `/download/` 和 `/pairing/` 的 Nginx 示例配置

### 当前 macOS 服务器配置

`download/one_click_ssh_mac.command` 已配置为：

- `PAIR_SERVICE_HOST`：内置 QuickSSH 服务器
- `PAIR_SERVICE_USER`：低权限配对账号
- `PAIR_SERVICE_PASSWORD`：helper 使用的内置配对凭据
- `DEFAULT_BRIDGE_HOST`：内置 QuickSSH 服务器
- `DEFAULT_BRIDGE_USER`：低权限配对账号
- `DEFAULT_BRIDGE_SSH_PORT`：`22`
- `DEFAULT_BRIDGE_PASSWORD`：会员代码校验通过后由 helper 使用的内置 bridge 凭据
- `QUICKSSH_MEMBERSHIP_API`：用于校验 5 位会员代码的 ConneX 接口
- `PAIR_WEB_BASE`：公网 `/pairing` 地址

远程模式只有在 ConneX 服务器确认该会员代码属于 Pro 账户后才会继续。

### 远程模式的两个选项

mac helper 保留了两条远程连接路径：

- `Use built-in server (no bridge password prompt)`
  输入 5 位 ConneX 会员代码并通过 Pro 校验后，使用 `DEFAULT_BRIDGE_HOST`、`DEFAULT_BRIDGE_USER`、`DEFAULT_BRIDGE_SSH_PORT` 中配置好的内置服务器。
- `Enter another bridge server`
  临时输入另一台 bridge 的 host、user、port 和 password。

`download/download.js` 会根据 `window.location.origin` 动态拼接下载命令，所以：

- 如果你把页面部署在 `https://your-domain.example/download/`
- 用户从页面复制出来的命令，就会自动下载：
  `https://your-domain.example/...`

也就是说，第一次 bootstrap 下载走的是你部署这个页面的域名。

### 怎么部署或切换服务器

1. 把 `download/` 目录上传到你的站点目录，例如：
   `/var/www/quickssh/download/`
2. 创建一个公开可读的配对目录，例如：
   `/home/quickssh/pairing-public/`
3. 配置 Web 服务器，让：
   - `/download/` 指向静态下载文件
   - `/pairing/` 指向 `pairing-public/`
4. 配置 `PAIR_SERVICE_*` 对应的 SSH 账号，确保它能上传和删除 `pairing-public/` 中的 JSON
5. 重载 Nginx
6. 打开你自己部署后的页面，再从页面复制启动命令

Nginx 示例文件在：

- `deploy/nginx-site.conf.example`

### 推荐的服务器账号设计

建议不要直接用管理员账号。

更稳的做法是拆成两个低权限账号：

- 配对记录账号：
  只负责往 `pairing-public/` 里上传和删除 JSON
- 默认桥接账号：
  负责接受 SSH 连接和反向隧道

这两个账号也可以合并成一个，但从隔离性和安全性看，分开会更稳。

### 一次完整部署的检查清单

1. 确认 `download/one_click_ssh_mac.command` 里的内置服务器配置；如果要切换服务器，再改这些值
2. 如果需要，调整 `download/index.html` 里的文案
3. 上传 `download/`
4. 配好 `/pairing/`
5. 检查：
   - `https://your-domain.example/download/`
   - `https://your-domain.example/download/one_click_ssh_mac.command`
   - `https://your-domain.example/download/one_click_ssh.bat`
6. 从页面复制 mac 启动命令运行一次
7. 确认第一次运行后已安装 `quick ssh`
8. 新开一个终端，确认直接输入 `quick ssh` 能启动

### 备注

- mac helper 在真正建立配对或反向隧道时，仍然需要访问你的网络服务
- Windows helper 保持通用模板风格，默认让使用者自己输入 bridge 信息
- 远程 QuickSSH 通过 5 位 ConneX 会员代码控制权限；内置 bridge 不再要求用户手动输入 bridge 密码
