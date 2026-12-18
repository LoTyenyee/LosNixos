# 所有"随图形会话启动、随会话结束"的桌面程序，统一在这里用 systemd 用户服务声明。
# 约定：不再往 ~/.config/autostart 或 hyprland startup.lua 里加 exec_cmd。
{ config, pkgs, lib, ... }:

let
  # 模板：wantedBy/partOf/after graphical-session.target = 等价于 Hyprland exec-once，
  # 但多了 systemctl --user status / journalctl --user -u / Restart / 依赖顺序。
  sessionSvc = name: cfg: {
    description = cfg.description or name;
    wantedBy = [ "graphical-session.target" ];
    partOf   = [ "graphical-session.target" ];
    wants    = cfg.wants or [ ];
    after    = [ "graphical-session.target" ] ++ (cfg.after or []);
    serviceConfig = {
      Type = cfg.type or "simple";
      ExecStart = cfg.exec;
      Restart = cfg.restart or "on-failure";
      RestartSec = 3;
    } // (cfg.serviceConfig or {});
  };
in
{
  systemd.user.services = {
    # ---------- 输入法 ----------
    # 目前唯一一处声明。包自带的 XDG autostart 在下面对应屏蔽，
    # 否则会和这里同时拉起两个 fcitx5（虽然 --replace 会顶掉一个，但属双重来源）。
    fcitx5 = sessionSvc "fcitx5" {
      description = "Fcitx5 input method daemon";
      exec = "${config.i18n.inputMethod.package}/bin/fcitx5 --replace";
      restart = "always";
    };

    # ---------- 代理客户端 ----------
    # 必须排在 dms.service 之后：DMS 是 Type=notify，其 READY 包含托盘 host
    # （org.kde.StatusNotifierWatcher）就绪；否则 app 启动时会因 watcher 尚未
    # 出现而注册 SNI 失败且不重试，表现为最小化到托盘后完全不可见。
    gui-for-singbox = sessionSvc "gui-for-singbox" {
      description = "GUI.for.SingBox (start minimised to tray)";
      exec = "/run/current-system/sw/bin/GUI.for.SingBox --window-start-state=minimised";
      wants = [ "dms.service" ];
      after = [ "dms.service" ];
      restart = "on-failure";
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
