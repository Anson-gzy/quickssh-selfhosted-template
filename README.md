# QuickSSH Self-Hosted Template

[中文说明](#中文说明) | [English](#english)

## English

### What this repository is

This repository is a self-hosted template for the QuickSSH download page and helper scripts.

It intentionally does **not** ship with any real bridge server, pairing server, domain, username, or password.
All private defaults were removed and replaced with `YOUR_*` placeholders so you can wire the project to your own infrastructure.

### What is included

- `download/index.html`
  The public download page.
- `download/download.js`
  Generates bootstrap commands from the current site origin, so users copy commands from **your** domain after deployment.
- `download/styles.css`
  Page styles.
- `download/one_click_ssh_mac.command`
  The macOS helper with local pairing, remote pairing, receive mode, and local `quickssh` installation.
- `download/one_click_ssh.bat`
  A generic Windows helper that asks the user for their own bridge details.
- `deploy/nginx-site.conf.example`
  An example Nginx site config for `/download/` and `/pairing/`.

### What you must configure before deployment

Open `download/one_click_ssh_mac.command` and replace the placeholders in the configuration block near the top:

- `PAIR_SERVICE_HOST`
- `PAIR_SERVICE_USER`
- `PAIR_SERVICE_PASSWORD`
- `DEFAULT_BRIDGE_HOST`
- `DEFAULT_BRIDGE_USER`
- `DEFAULT_BRIDGE_SSH_PORT`
- `PAIR_WEB_BASE`

Recommended setup:

- `PAIR_SERVICE_*`
  Use a restricted SSH account that can upload and delete JSON files inside your public pairing directory.
- `DEFAULT_BRIDGE_*`
  Use the bridge server you own and want the deployed page to offer as option 1.
  After these values are filled, users can choose `Use my configured server (password only)` and enter only the bridge password at runtime.
  The password is intentionally not stored in the public repository.
- `PAIR_WEB_BASE`
  Point this to your public pairing URL, for example:
  `https://your-domain.example/pairing`

If you do not replace the placeholders, the mac helper will stop with a configuration error instead of trying to connect anywhere.

### Remote mode options

The mac helper keeps two remote paths:

- `Use my configured server (password only)`
  Uses your configured `DEFAULT_BRIDGE_HOST`, `DEFAULT_BRIDGE_USER`, and `DEFAULT_BRIDGE_SSH_PORT`; the user only types the server password.
- `Enter another bridge server`
  Prompts for host, user, port, and password for a one-off bridge.

### How the first download command works

After deployment, the page does **not** hardcode this author's server.

`download/download.js` builds the bootstrap commands from `window.location.origin`, so:

- if you deploy the site at `https://your-domain.example/download/`
- the copied command will automatically download from `https://your-domain.example/...`

That means the initial bootstrap download runs through **your** server, not the original private server.

### How to deploy on your own server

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

1. Replace the `YOUR_*` placeholders in `download/one_click_ssh_mac.command`
2. Review `download/index.html` copy if you want your own product wording
3. Upload `download/`
4. Configure `/pairing/`
5. Test:
   - `https://your-domain.example/download/`
   - `https://your-domain.example/download/one_click_ssh_mac.command`
   - `https://your-domain.example/download/one_click_ssh.bat`
6. Run the copied mac bootstrap command
7. Confirm the first run installs `quickssh`
8. Confirm `quickssh` works in a new terminal session

### Notes

- The mac helper still needs network access when it actually uses pairing or reverse tunnels.
- The Windows helper is intentionally generic and expects the user to enter their own bridge information.
- This repository is a template, not a production-ready managed service.

---

## 中文说明

### 这个仓库是什么

这是一个 QuickSSH 下载页和 helper 脚本的自托管模板仓库。

仓库里已经主动去掉了所有真实的桥接服务器、配对服务、域名、用户名和密码，统一换成了 `YOUR_*` 占位符，避免别人直接连到原作者的私有服务器。

### 仓库里有什么

- `download/index.html`
  对外的下载页
- `download/download.js`
  会根据当前站点域名动态生成启动命令，所以部署后用户复制到的是你自己的域名
- `download/styles.css`
  页面样式
- `download/one_click_ssh_mac.command`
  macOS helper，包含本地配对、远程配对、接收模式，以及本地 `quickssh` 安装逻辑
- `download/one_click_ssh.bat`
  通用 Windows helper，默认让用户自己输入 bridge 信息
- `deploy/nginx-site.conf.example`
  `/download/` 和 `/pairing/` 的 Nginx 示例配置

### 部署前必须改哪些地方

先打开 `download/one_click_ssh_mac.command`，修改顶部配置块里的这些值：

- `PAIR_SERVICE_HOST`
- `PAIR_SERVICE_USER`
- `PAIR_SERVICE_PASSWORD`
- `DEFAULT_BRIDGE_HOST`
- `DEFAULT_BRIDGE_USER`
- `DEFAULT_BRIDGE_SSH_PORT`
- `PAIR_WEB_BASE`

推荐理解方式：

- `PAIR_SERVICE_*`
  这是“配对记录服务”用的 SSH 账号，它负责上传和删除 `pairing-public/` 里的 JSON 文件
- `DEFAULT_BRIDGE_*`
  这是你自己的默认桥接服务器，也就是 mac 远程模式里第一个选项会使用的服务器。
  填好后，用户选择 `Use my configured server (password only)` 时，只需要在运行时输入这台服务器的密码。
  密码不会写进公开仓库。
- `PAIR_WEB_BASE`
  这是公网访问配对 JSON 的地址，例如：
  `https://your-domain.example/pairing`

如果你没有把这些占位符改掉，mac helper 会直接提示“模板尚未配置完成”，而不是偷偷去连接任何服务器。

### 远程模式的两个选项

mac helper 保留了两条远程连接路径：

- `Use my configured server (password only)`
  使用你在 `DEFAULT_BRIDGE_HOST`、`DEFAULT_BRIDGE_USER`、`DEFAULT_BRIDGE_SSH_PORT` 中配置好的服务器；用户只需要输入这台服务器的密码。
- `Enter another bridge server`
  临时输入另一台 bridge 的 host、user、port 和 password。

### 为什么首条下载命令不会再走原来的服务器

部署后，页面不会写死原作者的域名。

`download/download.js` 会根据 `window.location.origin` 动态拼接下载命令，所以：

- 如果你把页面部署在 `https://your-domain.example/download/`
- 用户从页面复制出来的命令，就会自动下载：
  `https://your-domain.example/...`

也就是说，第一次 bootstrap 下载走的是**你自己的服务器**，不会再经过原来的私有站点。

### 怎么部署到你自己的服务器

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

1. 替换 `download/one_click_ssh_mac.command` 中的 `YOUR_*` 占位符
2. 如果需要，调整 `download/index.html` 里的文案
3. 上传 `download/`
4. 配好 `/pairing/`
5. 检查：
   - `https://your-domain.example/download/`
   - `https://your-domain.example/download/one_click_ssh_mac.command`
   - `https://your-domain.example/download/one_click_ssh.bat`
6. 从页面复制 mac 启动命令运行一次
7. 确认第一次运行后已安装 `quickssh`
8. 新开一个终端，确认直接输入 `quickssh` 能启动

### 备注

- mac helper 在真正建立配对或反向隧道时，仍然需要访问你的网络服务
- Windows helper 保持通用模板风格，默认让使用者自己输入 bridge 信息
- 这个仓库是模板，不是带托管后台的现成 SaaS
