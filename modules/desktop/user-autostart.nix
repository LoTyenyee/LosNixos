# 会话级 systemd 用户服务：只放"需要监督/自动重启/启动顺序依赖"的基础设施。
# 普通桌面应用（壁纸、启动器、托盘程序、Alma、magpie 等）由 Hyprland 的
# `~/.config/hypr/core/startup.lua` 启动（环境正确、重建不被打断）。
# 第三方软件自己管理的自启保留在 XDG autostart（~/.config/autostart），
# 包自带的 XDG 条目若不想启就在下面用 Hidden=true 覆盖。
{ config, pkgs, lib, ... }:

let
  home = config.users.users.qings.home;
  # 会话 PATH：NixOS 给 systemd 用户服务的默认 PATH 只有构建期的
  # coreutils/findutils/gnugrep/gnused/systemd，不含 /run/current-system/sw/bin。
  # 而 UWSM 会把 __NIXOS_SET_ENVIRONMENT_DONE=1 带进用户 manager，
  # 导致应用派生的登录 shell 跳过 /etc/zshenv 里的 set-environment，
  # 最终找不到 pi/starship 等系统包。这里把完整桌面会话 PATH 显式写进每个 unit，
  # 并清掉该标记让子登录 shell 重新加载环境。
  sessionPath = lib.concatStringsSep ":" [
    "${home}/.local/bin"
    "${home}/Apps/bin"
    "${home}/.npm/bin"
    "${home}/.bun/bin"
    "${home}/.cache/.bun/bin"
    "${home}/.pixi/bin"
    "${home}/.pi/agent/bin"
    "/run/wrappers/bin"
    "/run/current-system/sw/bin"
    "/etc/profiles/per-user/qings/bin"
    "${home}/.nix-profile/bin"
    "${home}/.local/share/flatpak/exports/bin"
    "/var/lib/flatpak/exports/bin"
  ];
  # 模板：wantedBy/partOf/after graphical-session.target = 等价于 Hyprland exec-once，
  # 但多了 systemctl --user status / journalctl --user -u / Restart / 依赖顺序。
  sessionSvc = name: cfg: {
    description = cfg.description or name;
    wantedBy = [ "graphical-session.target" ];
    partOf   = [ "graphical-session.target" ];
    wants    = cfg.wants or [ ];
    after    = [ "graphical-session.target" ] ++ (cfg.after or []);
    # 默认允许 nixos-rebuild switch 时随定义变化重启；网络关键服务可单独关掉。
    restartIfChanged = cfg.restartIfChanged or true;
    environment = {
      PATH = lib.mkForce sessionPath;
    };
    serviceConfig = {
      Type = cfg.type or "simple";
      ExecStart = cfg.exec;
      Restart = cfg.restart or "on-failure";
      RestartSec = 3;
      UnsetEnvironment = [ "__NIXOS_SET_ENVIRONMENT_DONE" ];
    } // (cfg.serviceConfig or {});
  };
in
{
  systemd.user.services = {
    # ---------- 输入法 ----------
    # 包自带的 XDG autostart 在下面屏蔽，否则会和这里同时拉起两个 fcitx5
    # （虽然 --replace 会顶掉一个，但属双重来源）。
    fcitx5 = sessionSvc "fcitx5" {
      description = "Fcitx5 input method daemon";
      exec = "${config.i18n.inputMethod.package}/bin/fcitx5 --replace";
      restart = "always";
    };

    # ---------- 代理客户端 ----------
    # 必须排在 dms.service 之后：DMS 是 Type=notify，其 READY 包含托盘 host
    # （org.kde.StatusNotifierWatcher）就绪；否则 app 启动时会因 watcher 尚未
    # 出现而注册 SNI 失败且不重试，表现为最小化到托盘后完全不可见。
    # 本机网络出口就在这里：重建时若被 switch-to-configuration 重启，代理会瞬断，
    # 依赖代理的下载/远程会话会被打断。故标记 restartIfChanged=false（写入
    # X-RestartIfChanged=false，switch 时列入 "would NOT restart"，进程保持不断）。
    # 注意：换新版本的 GUI.for.SingBox 后需要手动 `systemctl --user restart
    # gui-for-singbox` 才生效；若进程自己退出，Restart=on-failure 仍会拉起。
    gui-for-singbox = sessionSvc "gui-for-singbox" {
      description = "GUI.for.SingBox (start minimised to tray)";
      exec = "/run/current-system/sw/bin/GUI.for.SingBox --window-start-state=minimised";
      wants = [ "dms.service" ];
      after = [ "dms.service" ];
      restart = "on-failure";
      restartIfChanged = false;
    };
  };

  # ---------- 屏蔽包自带的 XDG autostart ----------
  # XDG_CONFIG_DIRS 里 /etc/xdg 排在 /run/current-system/sw/etc/xdg 之前，
  # 已实测 systemd-xdg-autostart-generator 按目录顺序"先见先得"，
  # 同名 desktop 文件带 Hidden=true 即不再生成 app-*@autostart.service。
  environment.etc."xdg/autostart/org.fcitx.Fcitx5.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Fcitx 5
    Hidden=true
  '';
}
