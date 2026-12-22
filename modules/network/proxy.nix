# 代理环境与 Sing-box：系统代理环境变量、本地网关、Proxychains 与防火墙放行。
#
# 架构（三条环，详见各段注释）：
#   应用环境变量 ──> 127.0.0.1:17890 (mihomo 网关, 用户级 systemd 服务 proxy-gateway)
#                      ├─ selector 选 upstream ──> SOCKS5 <upstream，默认 127.0.0.1:20122>（模式 on）
#                      └─ selector 选 DIRECT   ──> 内核直连（模式 off）
#   网关配置是运行时生成的 ~/.local/state/proxy-gateway/config.yaml（可写、可变），
#   不是 /nix/store 里的只读文件；状态（模式、上游地址）也放在那个目录：
#     mode      : on | off（历史值 singbox/direct 会自动迁移成 on/off）
#     upstream  : host:port（默认 127.0.0.1:20122）
#   proxy-mode 是唯一操作入口：status / on / off / upstream / listen / completion。
#   mihomo 内核由 NixOS 的 pkgs.mihomo（flake.lock 锁定版本）提供，路径在 systemd unit 的
#   ExecStart 和本脚本里；要换版本/内核改 my.proxyGateway.package（或 nix flake update）。
#   刻意不做 fallback / urltest 自动探测：切不切完全由人决定；网关服务被 systemd
#   Restart=always 拉起后，会按 state 文件恢复你上次手动选的模式。

{ config, pkgs, lib, ... }:

let
  cfg = config.my.proxyGateway;

  # ---------- 默认值（Nix 单一事实来源） ----------
  # 想改监听入口（默认 17890）时改这里；注意 ~/.config/environment.d/00-env.conf 和
  # ~/.config/hypr/core/env.lua 里也写死了同一个端口，需要一起改并重登。
  defaultUpstream = "${cfg.upstreamHost}:${toString cfg.upstreamPort}";

  # ---------- 补全脚本（同时装进系统目录，也可由 `proxy-mode completion` 输出） ----------
  zshCompletion = ''
    #compdef proxy-mode

    _proxy-mode() {
      local -a cmds
      cmds=(
        'status:显示当前模式、入口端口、上游及连通性'
        'on:打开代理（经上游转发）'
        'off:关闭代理，应急直连'
        'upstream:查看或修改上游 host:port（default 复位）'
        'listen:查看入口监听端口（由 Nix 声明）'
        'completion:输出补全脚本 (zsh|bash)'
        'help:帮助'
      )
      if (( CURRENT == 2 )); then
        _describe 'command' cmds
        return
      fi
      case $words[2] in
        upstream)
          if (( CURRENT == 3 )); then
            _values 'upstream' default ${defaultUpstream} 192.168.6.5:${toString cfg.upstreamPort}
          fi
          ;;
        completion)
          if (( CURRENT == 3 )); then
            _values 'shell' zsh bash
          fi
          ;;
        status)
          if (( CURRENT == 3 )); then
            _values 'option' --json
          fi
          ;;
      esac
    }
    _proxy-mode "$@"
  '';

  bashCompletion = ''
    _proxy_mode_complete() {
      local cur prev
      cur="''${COMP_WORDS[COMP_CWORD]}"
      prev="''${COMP_WORDS[COMP_CWORD-1]}"
      if [[ $COMP_CWORD -eq 1 ]]; then
        COMPREPLY=( $(compgen -W "status on off upstream listen completion help" -- "$cur") )
        return
      fi
      case "$prev" in
        upstream)   COMPREPLY=( $(compgen -W "default ${defaultUpstream} 192.168.6.5:${toString cfg.upstreamPort}" -- "$cur") ) ;;
        completion) COMPREPLY=( $(compgen -W "zsh bash" -- "$cur") ) ;;
        status)     COMPREPLY=( $(compgen -W "--json" -- "$cur") ) ;;
      esac
    }
    complete -F _proxy_mode_complete proxy-mode
  '';

  completionZshFile = pkgs.writeText "proxy-mode-completion.zsh" zshCompletion;
  completionBashFile = pkgs.writeText "proxy-mode-completion.bash" bashCompletion;

  proxyModeScript = pkgs.writeShellScriptBin "proxy-mode" ''
    set -euo pipefail

    LISTEN_PORT=${toString cfg.listenPort}
    CONTROL_PORT=${toString cfg.controlPort}
    DEFAULT_UPSTREAM="${defaultUpstream}"
    STATE_DIR="''${XDG_STATE_HOME:-$HOME/.local/state}/proxy-gateway"
    MODE_FILE="$STATE_DIR/mode"
    UPSTREAM_FILE="$STATE_DIR/upstream"
    CONFIG_FILE="$STATE_DIR/config.yaml"

    CURL="${pkgs.curl}/bin/curl"
    JQ="${pkgs.jq}/bin/jq"
    SCTL="${pkgs.systemd}/bin/systemctl"
    MIHOMO="${cfg.package}/bin/mihomo"
    API="http://127.0.0.1:$CONTROL_PORT/proxies/GATEWAY"
    UNIT="proxy-gateway"

    die() { echo "proxy-mode: $*" >&2; exit 1; }

    normalize_upstream() {
      local v="$1"
      [ "$v" = "default" ] && v="$DEFAULT_UPSTREAM"
      [[ "$v" =~ ^[0-9]+$ ]] && v="127.0.0.1:$v"
      if [[ ! "$v" =~ ^[A-Za-z0-9._-]+:[0-9]{1,5}$ ]]; then
        die "上游格式应为 host:port、纯端口号或 default（收到: $1）"
      fi
      local port="''${v##*:}"
      if (( port < 1 || port > 65535 )); then
        die "端口超出范围: $port"
      fi
      printf '%s\n' "$v"
    }

    read_mode() {
      if [ -f "$MODE_FILE" ]; then
        local m
        m="$(tr -d '[:space:]' < "$MODE_FILE")"
        case "$m" in
          on|singbox) echo on; return ;;
          off|direct) echo off; return ;;
        esac
      fi
      echo "on"
    }

    # mihomo API 里的 selector 名字 -> CLI 模式名
    mode_from_api() {
      case "$1" in
        upstream|singbox) echo on ;;
        DIRECT|direct) echo off ;;
        *) echo "$1" ;;
      esac
    }

    write_mode() {
      printf '%s\n' "$1" > "$MODE_FILE.tmp"
      mv "$MODE_FILE.tmp" "$MODE_FILE"
    }

    read_upstream() {
      if [ -f "$UPSTREAM_FILE" ]; then
        local u
        u="$(tr -d '[:space:]' < "$UPSTREAM_FILE")"
        if [[ "$u" =~ ^[A-Za-z0-9._-]+:[0-9]{1,5}$ ]]; then
          echo "$u"
          return
        fi
      fi
      echo "$DEFAULT_UPSTREAM"
    }

    write_upstream() {
      printf '%s\n' "$1" > "$UPSTREAM_FILE.tmp"
      mv "$UPSTREAM_FILE.tmp" "$UPSTREAM_FILE"
    }

    # 由 state 文件生成 mihomo 配置（可写路径，服务每次启动前重跑）
    prepare() {
      mkdir -p "$STATE_DIR"
      for f in "$MODE_FILE" "$UPSTREAM_FILE" "$CONFIG_FILE"; do
        chmod 600 "$f" 2>/dev/null || true
      done
      [ -f "$MODE_FILE" ] || write_mode on
      [ -f "$UPSTREAM_FILE" ] || write_upstream "$DEFAULT_UPSTREAM"
      write_mode "$(read_mode)"   # 把旧值 singbox/direct 归一成 on/off
      chmod 600 "$MODE_FILE" "$UPSTREAM_FILE"

      local up host port
      up="$(read_upstream)"
      host="''${up%:*}"
      port="''${up##*:}"

      local tmp="$CONFIG_FILE.tmp"
      cat > "$tmp" <<EOF
    mixed-port: $LISTEN_PORT
    bind-address: 127.0.0.1
    allow-lan: false
    mode: rule
    log-level: warning
    ipv6: false
    external-controller: 127.0.0.1:$CONTROL_PORT

    profile:
      store-selected: false
      store-fake-ip: false

    proxies:
      - name: upstream
        type: socks5
        server: $host
        port: $port
        udp: true

    proxy-groups:
      - name: GATEWAY
        type: select
        proxies: [upstream, DIRECT]

    rules:
      - MATCH,GATEWAY
    EOF
      mv "$tmp" "$CONFIG_FILE"
      chmod 600 "$CONFIG_FILE"
    }

    api_ready() {
      "$CURL" -fsS -m 0.5 "$API" >/dev/null 2>&1
    }

    wait_api() {
      local i
      for i in $(seq 1 40); do
        api_ready && return 0
        sleep 0.1
      done
      return 1
    }

    api_mode() {
      "$CURL" -fsS -m 1 "$API" 2>/dev/null | "$JQ" -r '.now // empty' 2>/dev/null || true
    }

    apply_mode() {
      local target
      case "$1" in
        off|direct) target="DIRECT" ;;
        on|singbox) target="upstream" ;;
        *) die "未知模式: $1" ;;
      esac
      "$CURL" -fsS -m 2 -X PUT "$API" \
        -H 'Content-Type: application/json' \
        -d "{\"name\":\"$target\"}" >/dev/null
    }

    # 选组切换只影响新连接；已建立的隧道会继续走旧出口（比如 off 后旧代理隧道还能用）。
    # 所以切换后主动断开所有现有连接，让新老流量立刻按新模式重连。
    purge_connections() {
      "$CURL" -fsS -m 2 -X DELETE "http://127.0.0.1:$CONTROL_PORT/connections" >/dev/null 2>&1 || true
    }

    upstream_reachable() {
      local up="$1" host port
      host="''${up%:*}"
      port="''${up##*:}"
      timeout 1 bash -c "exec 3<>/dev/tcp/$host/$port" >/dev/null 2>&1
    }

    unit_state() {
      "$SCTL" --user is-active "$UNIT" 2>/dev/null | head -1 || true
    }

    cmd_status_json() {
      local mode listen up reachable active
      mode="$(api_mode)"
      if [ -n "$mode" ]; then mode="$(mode_from_api "$mode")"; else mode="(api不可达)"; fi
      up="$(read_upstream)"
      if upstream_reachable "$up"; then reachable=true; else reachable=false; fi
      active="$(unit_state)"
      "$JQ" -n \
        --arg mode "$mode" \
        --arg listen "127.0.0.1:$LISTEN_PORT" \
        --arg upstream "$up" \
        --arg default_upstream "$DEFAULT_UPSTREAM" \
        --arg control "127.0.0.1:$CONTROL_PORT" \
        --arg service "$active" \
        --argjson upstream_reachable "$reachable" \
        '{mode:$mode, listen:$listen, upstream:$upstream, default_upstream:$default_upstream, control:$control, service:$service, upstream_reachable:$upstream_reachable}'
    }

    cmd_status() {
      local mode up active reach
      mode="$(api_mode)"
      if [ -n "$mode" ]; then mode="$(mode_from_api "$mode")"; else mode="(api不可达)"; fi
      up="$(read_upstream)"
      active="$(unit_state)"
      if upstream_reachable "$up"; then reach="可达"; else reach="不可达"; fi

      case "$mode" in
        on)  echo "模式:     on  (经上游代理)" ;;
        off) echo "模式:     off (直连)" ;;
        *)   echo "模式:     $mode" ;;
      esac
      echo "入口:     127.0.0.1:$LISTEN_PORT  (HTTP + SOCKS5；环境变量指向这里)"
      if [ "$up" = "$DEFAULT_UPSTREAM" ]; then
        echo "上游:     $up  (默认，当前$reach)"
      else
        echo "上游:     $up  (非默认，当前$reach；默认 $DEFAULT_UPSTREAM)"
      fi
      echo "控制口:   127.0.0.1:$CONTROL_PORT  (mihomo API)"
      echo "网关服务: ''${active:-unknown}  ($UNIT, user)"
      echo "状态目录: $STATE_DIR"
    }

    cmd_switch() {
      local mode="$1"
      case "$mode" in
        singbox) mode=on ;;
        direct)  mode=off ;;
      esac
      prepare
      write_mode "$mode"
      if api_ready; then
        apply_mode "$mode" || die "mihomo API 切换失败"
        purge_connections
        case "$mode" in
          off) echo "已切换到 off（直连；已保存，重启后保持）" ;;
          on)  echo "已切换到 on（经上游 $(read_upstream)；已保存，重启后保持）" ;;
        esac
      else
        echo "proxy-mode: mihomo API 不可达，已保存模式 $mode；服务启动后会自动应用" >&2
        echo "  （先看看 $UNIT 是否在运行: systemctl --user status $UNIT）" >&2
        exit 1
      fi
    }

    cmd_upstream() {
      prepare
      if [ "$#" -eq 0 ]; then
        local up cur
        up="$(read_upstream)"
        echo "当前上游: $up"
        echo "默认上游: $DEFAULT_UPSTREAM"
        echo "状态文件: $UPSTREAM_FILE"
        echo "修改用法: proxy-mode upstream <host:port|端口号|default>"
        return
      fi
      local new old mode
      new="$(normalize_upstream "$1")"
      old="$(read_upstream)"
      if [ "$new" = "$old" ]; then
        echo "上游已经是 $new"
        return
      fi
      write_upstream "$new"
      prepare
      if ! "$MIHOMO" -t -d "$STATE_DIR" -f "$CONFIG_FILE" >/dev/null 2>&1; then
        write_upstream "$old"
        prepare
        die "新配置未通过 mihomo 校验，已恢复 $old"
      fi
      mode="$(read_mode)"
      echo "上游改为 $new，重启网关服务并恢复模式 $mode ..."
      "$SCTL" --user restart "$UNIT" || die "重启 $UNIT 失败（尝试: systemctl --user restart $UNIT）"
      if wait_api; then
        apply_mode "$mode" || true
      else
        echo "proxy-mode: 等待网关 API 超时，请检查 systemctl --user status $UNIT" >&2
        exit 1
      fi
      echo "完成：上游 $new，模式 $(mode_from_api "$(api_mode)")"
    }

    cmd_listen() {
      echo "入口监听: 127.0.0.1:$LISTEN_PORT"
      echo "声明位置: /etc/nixos/modules/network/proxy.nix 的 config.my.proxyGateway.listenPort"
      echo "同端口还写在: ~/.config/environment.d/00-env.conf 与 ~/.config/hypr/core/env.lua"
      echo "修改监听口需要改 Nix 选项 + 同改上述两个文件 + rebuild + 重新登录会话。"
    }

    cmd_completion() {
      case "''${1:-}" in
        zsh)  cat "${completionZshFile}" ;;
        bash) cat "${completionBashFile}" ;;
        *) die "用法: proxy-mode completion <zsh|bash>" ;;
      esac
    }

    cmd_help() {
      cat <<'EOF'
    proxy-mode — 本机代理网关的手动道岔（端口等见 proxy-mode status）

    用法:
      proxy-mode [status] [--json]     查看模式、入口端口、上游端口/连通性、服务状态
      proxy-mode on                    打开代理：经上游 SOCKS5 转发（默认）
      proxy-mode off                   关闭代理：应急直连
      proxy-mode upstream              查看当前上游
      proxy-mode upstream <host:port>  修改上游（也支持纯端口号、default 复位）
      proxy-mode listen                查看入口监听端口及其声明位置
      proxy-mode completion <zsh|bash> 输出补全脚本
      proxy-mode help                  本帮助
      （旧名 singbox / direct 仍兼容，分别等同 on / off）

    模式会被保存，mihomo 服务被拉起或重启后按上次手动选择恢复；
    应急直连不会因为网关重启而悄悄跳回已挂掉的上游。
    EOF
    }

    cmd="''${1:-status}"
    [ "$#" -gt 0 ] && shift || true

    case "$cmd" in
      _prepare)
        prepare
        ;;
      _restore)
        # systemd ExecStartPost：服务起来后按 state 文件恢复模式
        if wait_api; then
          m="$(read_mode)"
          apply_mode "$m" 2>/dev/null || true
        fi
        ;;
      status)
        if [ "''${1:-}" = "--json" ]; then
          cmd_status_json
        else
          cmd_status
        fi
        ;;
      on|off)
        cmd_switch "$cmd"
        ;;
      singbox|direct)
        cmd_switch "$cmd"   # 兼容旧名
        ;;
      upstream)
        cmd_upstream "$@"
        ;;
      listen)
        cmd_listen
        ;;
      completion)
        cmd_completion "$@"
        ;;
      help|-h|--help)
        cmd_help
        ;;
      *)
        die "未知命令: $cmd（用 proxy-mode help 查看用法）"
        ;;
    esac
  '';

  proxyModePkg = pkgs.symlinkJoin {
    name = "proxy-mode";
    paths = [
      proxyModeScript
      (pkgs.writeTextDir "share/zsh/site-functions/_proxy-mode" zshCompletion)
      (pkgs.writeTextDir "share/bash-completion/completions/proxy-mode" bashCompletion)
    ];
  };
in
{
  # ---------- 端口声明（单一事实来源） ----------
  options.my.proxyGateway = {
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.mihomo;
      description = "网关数据面内核（默认 pkgs.mihomo；换版本/换实现只改这里，CLI on/off 不变）";
    };
    listenPort = lib.mkOption {
      type = lib.types.port;
      default = 17890;
      description = "网关监听入口端口（环境变量统一指向它；改动需重登会话）";
    };
    controlPort = lib.mkOption {
      type = lib.types.port;
      default = 17891;
      description = "mihomo 本机控制 API 端口（仅 loopback）";
    };
    upstreamHost = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "默认上游主机（sing-box SOCKS5）";
    };
    upstreamPort = lib.mkOption {
      type = lib.types.port;
      default = 20122;
      description = "默认上游端口（sing-box mixed in）";
    };
  };

  config = {
    # ---------- 代理网关（mihomo, 用户级 systemd 服务，手动 selector） ----------
    # 为什么不用 services.mihomo：那是 root/DynamicUser/ProtectSystem=strict 的系统服务，
    # 配置在 /nix/store 只读，普通用户 CLI 没法改上游端口；改成用户服务后状态目录
    # (~/.local/state/proxy-gateway) 可写，proxy-mode 自己就能改配置并重启服务。
    environment.systemPackages = [ proxyModePkg ];

    systemd.user.services.proxy-gateway = {
      description = "mihomo proxy gateway (127.0.0.1:${toString cfg.listenPort} -> upstream / DIRECT, manual switch)";
      wantedBy = [ "default.target" ];
      serviceConfig = {
        Type = "simple";
        # 每次启动前由 state 文件重新生成 config.yaml
        ExecStartPre = "${proxyModeScript}/bin/proxy-mode _prepare";
        ExecStart = "${cfg.package}/bin/mihomo -d %h/.local/state/proxy-gateway -f %h/.local/state/proxy-gateway/config.yaml";
        # 服务就绪后恢复上次手动选择的模式（on / off）
        ExecStartPost = "${proxyModeScript}/bin/proxy-mode _restore";
        Restart = "always";
        RestartSec = 2;
      };
    };

    # 系统服务全局代理环境变量（指向网关，而非 sing-box）
    systemd.globalEnvironment = {
      http_proxy  = "http://127.0.0.1:${toString cfg.listenPort}";
      https_proxy = "http://127.0.0.1:${toString cfg.listenPort}";
      all_proxy   = "socks5://127.0.0.1:${toString cfg.listenPort}";
      no_proxy    = "localhost,127.0.0.1,::1";
    };

    # ---------- Proxychains 终端代理 ----------
    programs.proxychains = {
      enable = true;
      proxies = {
        localProxy = {
          type = "socks5";
          host = "localhost";
          port = toString cfg.listenPort;
        };
      };
    };

    # ---------- 代理与 Sing-box 相关端口放行 ----------
    # 20122 保留放行：mihomo 上游和 Podman 容器（host.containers.internal:20122）
    # 都直接连 sing-box；网关入口/控制口只监听 loopback，无需开墙。
    # 56789 放行：GUI.for.SingBox 监听在 *:56789，需对外网/局域网访问时使用。
    networking.firewall.allowedTCPPorts = [ cfg.upstreamPort 56789 ];
    networking.firewall.allowedUDPPorts = [ cfg.upstreamPort ];
  };
}
