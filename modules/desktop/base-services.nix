# 桌面基础守护进程与后台服务：Polkit、GVFS、UDisks2、UPower、Flatpak、Elephant。

{ config, pkgs, ... }:

{
  security.polkit.enable = true;
  # 新版 nixpkgs 默认不再生成 setuid 的 pkexec（/run/wrappers/bin/pkexec）。
  # GUI.for.SingBox 的「授予特权」按钮靠 `pkexec setcap ...` 给核心加
  # cap_net_admin,cap_net_raw（TUN 模式必需），没有该 wrapper 时 pkexec 以
  # “pkexec must be setuid root” 静默失败。注意：这会让全系统多一个 setuid
  # root 的通用提权入口（polkit 默认仍要求 wheel 认证）。
  security.polkit.enablePkexecWrapper = true;
  services.flatpak.enable = true;

  # ---------- 无障碍（AT-SPI2）----------
  # 注册 org.a11y.Bus 会话总线服务，供 AT-SPI 客户端/工具使用。
  # 未启用时该模块会设置 NO_AT_BRIDGE=1 / GTK_A11Y=none。
  services.gnome.at-spi2-core.enable = true;

  # 打开无障碍「启用状态」（org.a11y.Status.IsEnabled）。
  # 该标志由 at-spi-bus-launcher 自己持有，初始为 false，只有辅助技术客户端
  # 在无障碍总线上注册事件监听时才变 true（并把结果回写 dconf 的
  # toolkit-accessibility —— 所以那个 dconf 键是「输出」不是「输入」，单独设它无效）。
  # GNOME 会话由 GNOME Shell / Orca 去注册，纯 Hyprland + uwsm 无人注册，
  # 于是 GTK/Qt/Chrome 一直不导出无障碍树。这里在会话启动时直接置位。
  # 注意：这是运行时状态，launcher 中途重启会复位，本服务每次会话只跑一次。
  systemd.user.services.at-spi-enable = {
    description = "Enable AT-SPI accessibility bus status (non-GNOME session)";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # 等会话总线上的 org.a11y.Bus 出现（D-Bus 按需激活），再置 IsEnabled=true。
      ExecStart = "${pkgs.bash}/bin/bash -c 'until ${pkgs.glib}/bin/gdbus call --session --dest org.a11y.Bus --object-path /org/a11y/bus --method org.freedesktop.DBus.Properties.Set org.a11y.Status IsEnabled \"<true>\" >/dev/null 2>&1; do sleep 1; done'";
    };
  };

  services.gvfs.enable = true;
  services.udisks2.enable = true;
  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;

  # ---------- Elephant 桌面索引/启动器后台 ----------
  services.elephant.enable = true;
  systemd.user.services.elephant.environment.PATH = pkgs.lib.mkForce (
    "/run/wrappers/bin:/run/current-system/sw/bin:" +
    "/etc/profiles/per-user/qings/bin:/home/qings/.nix-profile/bin:" +
    "/home/qings/.local/share/flatpak/exports/bin:/var/lib/flatpak/exports/bin:" +
    "${pkgs.bash}/bin"
  );
}
