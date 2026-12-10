# 桌面合成器：Hyprland、uwsm、xdg-portal 与 dux-shell。

{ config, pkgs, ... }:

{
  programs.hyprland = {
    enable = true;
    xwayland.enable = true;
    withUWSM = true;
  };

  # ---------- X11 / XWayland 工具 ----------
  # xrdb：给 XWayland 下发 Xft.dpi（内容见 ~/.config/hypr/Xresources）。
  # Hyprland 的 force_zero_scaling 让 X11 程序按 1:1 物理像素渲染，只认 Xft.dpi，
  # 不设就只有应有大小的 1/1.6；设成 154（1.6 x 96）后 X11 程序自己按 1.6 渲染。
  # 只影响 X11/XWayland 程序，Wayland 原生程序仍由合成器 scale 负责。
  environment.systemPackages = [ pkgs.xorg.xrdb ];

  # ---------- XDG Desktop Portal ----------
  xdg.portal = {
    enable = true;
    extraPortals = [
      pkgs.xdg-desktop-portal-gtk
      pkgs.xdg-desktop-portal-hyprland
    ];
  };

  # ---------- Dux Shell ----------
  programs.dux-shell = {
    enable = true;
    systemd = {
      enable = true;             # Systemd service for auto-start
      restartIfChanged = true;   # Auto-restart dms.service when dms-shell changes
    };
  };
}
