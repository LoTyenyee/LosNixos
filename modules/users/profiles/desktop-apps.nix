# 日常桌面应用程序、系统管理工具、办公、IM 与多媒体软件。

{ config, pkgs, ... }:

let
  # ---------- 带 VA-API 开关的 Chrome ----------
  # 驱动层（nvidia-vaapi-driver）已就绪，但 Chrome 还需要 feature flag 才会启用 VA-API；
  # 而 Chrome 156 的二进制里没有 *flags.conf 支持，flag 只能由包装脚本提供。
  # 这里用 symlinkJoin + makeWrapper 把 flag 注入启动器，并同步改写 .desktop 的 Exec，
  # 让菜单/launcher（walker/elephant）启动的也是带 flag 的那个。
  google-chrome-vaapi = pkgs.symlinkJoin {
    name = "google-chrome-vaapi";
    paths = [ pkgs.google-chrome ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      # NVIDIA 上启用 VA-API 所需的一组 feature flag（AcceleratedVideoDecodeLinux* 是
      # 新版 Chrome 里 VaapiVideoDecoder 的替身，VaapiOnNvidiaGPUs 才允许走 NVIDIA 驱动）
      wrapProgram $out/bin/google-chrome-stable \
        --add-flags "--enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL,VaapiOnNvidiaGPUs,VaapiIgnoreDriverChecks" \
        --add-flags "--ignore-gpu-blocklist"

      # symlinkJoin 输出里的 .desktop 是指向原包的符号链接，直接改会写穿到只读 store；
      # 因此先删掉再重新生成，把 Exec 指向带 flag 的启动器。
      for f in $out/share/applications/*.desktop; do
        src="${pkgs.google-chrome}/share/applications/$(basename "$f")"
        rm -f "$f"
        sed -e "s|${pkgs.google-chrome}/bin/google-chrome-stable|$out/bin/google-chrome-stable|g" \
            "$src" > "$f"
      done
    '';
  };

  # ---------- 带 NVENC 库路径的 OBS ----------
  # obs-nvenc.so 会启动辅助进程 obs-nvenc-test 自检 NVENC，该辅助二进制自身没有
  # /run/opengl-driver/lib 的 RUNPATH，dlopen("libnvidia-encode.so.1") 失败后 OBS
  # 就会禁用 NVENC，只剩软件 x264。这里给 OBS 启动器补上库路径，子进程会自动继承；
  # 只影响 OBS，不把 NVIDIA 库目录塞进全局 LD_LIBRARY_PATH。
  obs-studio-nvenc = pkgs.symlinkJoin {
    name = "obs-studio-nvenc";
    paths = [ pkgs.obs-studio ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/obs --prefix LD_LIBRARY_PATH : /run/opengl-driver/lib
    '';
  };

  # WebKitGTK 运行期需要的 GSettings schema 与 GStreamer 插件目录。
  # go-musicfox 通过 purego 动态加载 WebKitGTK，不会经过 wrapGAppsHook，
  # 这些路径需要由 wrapper 手动补上：
  # - 缺 GSettings schema 时 GTK/WebKit 设置初始化异常，登录页只显示白底，内容几乎不可见；
  # - 缺 GStreamer 插件时 WebKit 媒体后端会刷 appsink/appsrc/autoaudiosink 找不到的错误。
  webkitGsettingsDataDirs = pkgs.lib.concatStringsSep ":" [
    "${pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${pkgs.gsettings-desktop-schemas.name}"
    "${pkgs.gtk3}/share/gsettings-schemas/${pkgs.gtk3.name}"
  ];
  webkitGstPluginPath = pkgs.lib.makeSearchPathOutput "lib" "lib/gstreamer-1.0" (
    with pkgs.gst_all_1; [
      gstreamer
      gst-plugins-base
      gst-plugins-good
      gst-libav
    ]
  );
in
{
  environment.systemPackages = with pkgs; [
    # ---------- 系统与桌面小工具 ----------
    nixos-anywhere
    dig
    mtr
    glib
    wget
    xdg-user-dirs
    busybox
    neovim
    kitty
    nemo-with-extensions
    yazi
    wl-clipboard
    hardinfo2
    playerctl
    elephant
    walker
    libnotify
    brightnessctl
    ddcutil
    dotnet-runtime
    kdePackages.ark
    ouch
    pkgs.unstable.peazip      # 追新：11.5.x
    _7zip-zstd-rar
    unrar
    hyprpolkitagent
    hyprpaper
    obs-studio-nvenc
    hyprshot
    # 截图/输入后端：供 computer-use-linux 等外部工具在 PATH 上调用
    grim      # Wayland 截图（wlr-screencopy；hyprshot 内部也用它）
    wtype     # Wayland 文本/键盘注入（zwp_virtual_keyboard）
    hyprpicker
    hyprlock
    hypridle
    hyprshutdown
    hyprsunset
    hyprsysteminfo
    hyprland-qt-support
    fastfetch
    qt6Packages.fcitx5-configtool
    mission-center
    adwaita-icon-theme
    papirus-icon-theme
    pavucontrol
    blueman
    bluez-tools
    fd
    iptables
    ncdu
    smartmontools
    podman-compose
    podman-desktop
    kubectl
    gparted
    rclone
    nmap
    arp-scan
    remmina
    tigervnc
    retry
    htop

    # ---------- 浏览器与视听 ----------
    kdePackages.kdenlive
    # 需要原版（不带 flag）对比测试时，把 google-chrome-vaapi 换成 google-chrome 即可
    google-chrome-vaapi
    firefox
    celluloid
    swayimg
    openlist
    scrcpy
    # ---------- musicfox 网页登录（WebKitGTK HTTPS）----------
    # go-musicfox 的网页登录会动态 dlopen WebKitGTK；WebKit 的 HTTPS 依赖
    # glib-networking 提供的 GIO TLS 模块（libgiognutls.so）。交互式终端里的
    # GIO_EXTRA_MODULES 默认只有 gvfs/dconf，不含 glib-networking，登录页因此报
    # "TLS support is not available"。用 wrapper 把 glib-networking 的模块目录
    # 前置进 GIO_EXTRA_MODULES；同时补上 GSettings schema 与 GStreamer 插件目录，
    # 避免 HTTPS 通了之后登录页又因 GTK/WebKit 设置初始化异常而白屏
    # （追新：5.3.x）。
    (pkgs.unstable.go-musicfox.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.makeWrapper ];
      postFixup = (old.postFixup or "") + ''
        wrapProgram $out/bin/musicfox \
          --prefix GIO_EXTRA_MODULES : "${pkgs.glib-networking}/lib/gio/modules" \
          --prefix XDG_DATA_DIRS : "${webkitGsettingsDataDirs}" \
          --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : "${webkitGstPluginPath}" \
          --prefix GST_PLUGIN_SYSTEM_PATH : "${webkitGstPluginPath}"
      '';
    }))

    # ---------- 社交通讯与日常办公 ----------
    # 追新包（pkgs.unstable.*）由 flake.nix 的 nixpkgs-unstable 输入提供

    # QQ 的 avsdk/librtmp.so 需要 libhogweed.so.6 / libnettle.so.8，但 unstable
    # 当前 nettle 4.0 只提供 .so.7 / .so.9，autoPatchelf 找不到对应 soname。
    # 补入主 nixpkgs 的 nettle 3.10.2 作为 buildInput，让 autoPatchelf 能定位。
    (pkgs.unstable.qq.overrideAttrs (old: {
      buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.nettle ];
    }))
    pkgs.unstable.telegram-desktop
    wechat
    # wpsoffice-cn
    libreoffice
    obsidian
    # zotero
    kdePackages.okular
    feishu
    # ---------- Sing-box 客户端包装 ----------
    (gui-for-singbox.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or []) ++ [ makeWrapper ];
      postInstall = (old.postInstall or "") + ''
        wrapProgram $out/bin/GUI.for.SingBox \
          --set __NV_DISABLE_EXPLICIT_SYNC 1
      '';
    }))

    # ---------- 下载工具 (含证书修复) ----------
    ## 修复 HTTPS 下载报 "unable to get local issuer certificate (20)"：
    # rayburst 捆绑的预编译引擎 aria2-next（上游 Ubuntu CI 编译）把 CA 证书库
    # 路径硬编码为 FHS 路径，NixOS 上不存在，导致 TLS 验证失败。
    # 应用侧无解：Rayburst 每次启动重写 engine/aria2.conf，且其 aria2 选项
    # 白名单（src/shared/aria2Options.json）不含 ca-certificate。
    # 故用 wrapper 给引擎追加命令行参数（命令行优先级高于 conf，免疫重写）。
    # 待 nixpkgs/rayburst 上游修复后可整体删除本 override。
    (pkgs.unstable.rayburst.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ makeWrapper ];
      postFixup = (old.postFixup or "") + ''
        wrapProgram $out/bin/aria2-next \
          --add-flags "--ca-certificate=/etc/ssl/certs/ca-certificates.crt"
      '';
    }))
  ];

  # ---------- 默认终端（修复 Nemo 的“在终端中打开”）----------
  # Nemo 打开终端时读取 org.cinnamon.desktop.default-applications.terminal 的 exec，
  # 该 schema 默认值是 gnome-terminal，本机只装了 kitty，所以命令式 dconf write 只是临时方案。
  # 这里用 NixOS 的 dconf 声明式数据库把它固定为 kitty，并锁定该键避免用户级 dconf 覆盖。
  # 以后换终端只需改这里的 exec（并重建系统）；若希望允许用户自己覆盖，可删掉 locks。
  programs.dconf = {
    enable = true;
    profiles.user.databases = [
      {
        settings = {
          "org/cinnamon/desktop/applications/terminal" = {
            exec = "kitty";
          };
        };
        locks = [ "/org/cinnamon/desktop/applications/terminal/exec" ];
      }
    ];
  };
}
