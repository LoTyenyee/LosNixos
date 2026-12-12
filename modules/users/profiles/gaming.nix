# 游戏运行环境、模拟器与娱乐配置。

{ config, pkgs, inputs, ... }:

let
  wrappers = import ../../../lib/wrappers.nix { inherit pkgs; };
  inherit (wrappers) mkScaled;

  # 个人仓库 LosFlake 里打包的软件（见 /home/qings/Projects/LosFlake）
  inherit (inputs.LosFlake.packages.${pkgs.stdenv.hostPlatform.system}) celemod;
in
{
  # ---------- Steam 运行时 ----------
  # 不再设 GDK_SCALE=2：X11/XWayland 侧已由 Xft.dpi=154 统一放大 1.6 倍
  # （见 ~/.config/hypr/Xresources + core/startup.lua）。GDK_SCALE 会与之相乘
  # （2 x 1.6 = 3.2），Steam 界面会大到没法用。
  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
    dedicatedServer.openFirewall = true;
  };

  # ---------- 游戏客户端与辅助工具 ----------
  environment.systemPackages = with pkgs; [
    celemod # LosFlake: Celeste Mod 管理器（模块上方 let 中取自 inputs.LosFlake）
    steam-run
    protonup-rs
    bottles
    olympus
    osu-lazer
    prismlauncher

    # HMCL (Minecraft 启动器)
    # HMCL 是 JavaFX（XWayland）。JavaFX 支持分数缩放：HMCL 会把 HMCL_UI_SCALE
    # 转成 glass.gtk.uiScale。实测 1.6 真的生效（日志 Screen 1: 2560x1440 @1.6x，
    # 逻辑 1600x900），字与控件都清晰。也接受 160% / 154dpi 写法。
    (mkScaled "hmcl-scaled" hmcl "hmcl" "--set HMCL_UI_SCALE 1.6")
  ];
}
