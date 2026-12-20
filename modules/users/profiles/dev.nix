# 开发环境软件包与工具链（语言运行时、构建工具、调试器、兼容运行层、AI Agent）。

{ config, pkgs, inputs, ... }:

let
  # magpie（AI 订阅统一网关）：取官方 flake 的桌面版，含 CLI/TUI/网关
  inherit (inputs.magpie.packages.${pkgs.stdenv.hostPlatform.system}) magpie;

  # alma（AI 助手桌面应用）：个人仓库 LosFlake 里打包的软件（官方 .deb 重打包，仅 x86_64-linux）
  inherit (inputs.LosFlake.packages.${pkgs.stdenv.hostPlatform.system}) alma;
in
{
  # ---------- Nix-ld (运行预编译动态链接 ELF 二进制) ----------
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      zlib zstd stdenv.cc.cc.lib glib libGL libxkbcommon fontconfig
      libxshmfence freetype wayland libxcb-cursor libxcb-image
      libxcb-keysyms libxcb-render-util libxcb-wm libx11 libxext
      libxi libxrender fuse3 libxrandr libxcursor libxcomposite
      libxdamage libxfixes libxcb dbus webkitgtk_4_1 gtk3
      glib-networking gdk-pixbuf cairo pango libsoup_3
      vulkan-loader
    ];
  };

  # 曾用 environment.variables.LD_LIBRARY_PATH 全局注入 nix-ld 的库目录，但那会让 431 个
  # 目录参与**所有**进程的库搜索，可能覆盖程序自带的库版本（ABI 撞车）。nix-ld 本身走
  # NIX_LD + NIX_LD_LIBRARY_PATH，不需要它；需要它的交互式开发场景改由 zsh 的
  # interactiveShellInit 提供（见 users/qings.nix），作用域只到终端里启动的程序。

  # ---------- AppImage 兼容层 ----------
  programs.appimage = {
    enable = true;
    binfmt = true;
    package = pkgs.appimage-run.override {
      extraPkgs = pkgs: with pkgs; [
        libepoxy
        libgpg-error
      ];
    };
  };

  # ---------- 软件开发工具包 ----------
  environment.systemPackages = with pkgs; [
    # 基础版本控制与多端工具
    gh
    git
    github-desktop
    yq
    bubblewrap
    socat
    ripgrep
    termius
    android-tools

    # Node / JS / TS
    nodejs
    typescript
    bun
    typescript-language-server

    # C / C++ 构建体系
    clang
    clang-tools
    lldb
    cmake
    ninja
    gnumake
    bintools

    # Python 生态
    python3
    pkgs.unstable.pixi     # 追新：0.86.x
    pkgs.unstable.uv       # 追新：0.13.13

    # Rust 生态
    rustc
    cargo
    pkgs.unstable.rust-analyzer  # 追新：每周滚动快照
    clippy
    rustfmt

    # Go 生态
    go
    gopls
    delve
    golangci-lint

    # 编辑器
    vscode.fhs

    # 排版与文档
    typst

    # LaTeX：TeX Live Medium（~1GB 下载）+ 中文支持（ctex / xeCJK / fandol 字体）
    (texliveMedium.withPackages (ps: with ps; [
      ctex
      xecjk
      fandol
    ]))

    # AI Agents（追新主力：这几个更新最频繁，见 flake.nix 的 nixpkgs-unstable）
    lmstudio
    # cc-switch
    pkgs.unstable.codex
    pkgs.unstable.claude-code
    pkgs.unstable.antigravity-cli
    pkgs.unstable.pi-coding-agent
    magpie # 官方 flake (yetone/magpie-releases): 统一各 AI 订阅给各 Agent
    alma # LosFlake: AI 助手桌面应用（经模块 let 取自 inputs.LosFlake）
  ];
}
