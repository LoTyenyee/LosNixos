{ config, pkgs, ... }:

let
  # ---------- XWayland 缩放包装器 ----------
  # 本机缩放模型（2026-10 定稿，hyprland.lua 的 xwayland 段有同样的说明）：
  #  * 合成器对显示器做 scale 1.6 → Wayland 原生程序（GTK/Qt/Electron/Chromium）
  #    自动正确，绝不能再给它们设 GDK_SCALE/QT_SCALE_FACTOR（会乘成 1.6x1.6=2.56）。
  #  * XWayland 开了 force_zero_scaling → X 画布 = 2560x1440 @96dpi，1:1 物理像素：
  #    清晰，但按 1x 逻辑尺寸渲染 → 只有应有大小的 1/1.6。
  #  * 所以每个 X11 程序都要自己按 1.6 渲染，且这些变量只能按程序设，不能全局。
  # symlinkJoin 保留原包的 share/applications 与图标，否则 walker / 应用菜单搜不到。
  # 注意 programs.steam.package 也能吃这个助手（Steam 用 GDK_SCALE，见下方 Steam 段）。
  mkScaled = name: pkg: bin: wrapperArgs:
    pkgs.symlinkJoin {
      inherit name;
      paths = [ pkg ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = "wrapProgram $out/bin/${bin} ${wrapperArgs}";
    };
in
{
  imports = [
    ./hardware-configuration.nix
    ./label-studio.nix
    ./astrbot.nix
  ];

  # ---------- Bootloader ----------
  boot.loader = {
    systemd-boot.enable = false;
    grub = {
      enable = true;
      device = "nodev";
      efiSupport = true;
      useOSProber = true;
      theme = pkgs.catppuccin-grub.override {
        flavor = "mocha";
      };
    };
    efi.canTouchEfiVariables = true;
  };

  # tuxedo-drivers 4.20.1 的 Makefile 把 $(MAKEFLAGS) 展开进 recipe；新版 nixpkgs 的
  # kernelModuleMakeFlags 含 cmd_sign=...$(space)$@（MAKEFLAGS 中转义成 $$(space)），
  # bash 会当 $$(PID)+( 而报语法错误。让子 make 从环境继承变量即可（保留 kmodigest 签名，
  # 签名证书是 nixpkgs 组装 linux-modules 必需的）。--replace-fail 保证上游改了就报错。
  # TODO: nixpkgs 修复 cmd_sign/MAKEFLAGS 互操作后删掉这段。
  boot.kernelPackages = pkgs.linuxPackages.extend (final: prev: {
    tuxedo-drivers = prev.tuxedo-drivers.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace Makefile --replace-fail ' $(MAKEFLAGS)' ""
      '';
    });
  });
  boot.kernelParams = [ "resume=UUID=32a6a3c5-1ece-42cf-b802-9cb043a56e21" ];
  boot.kernelModules = ["usbmon"];

  # ---------- 内核参数 ----------
  networking.hostName = "nixos";
  networking.networkmanager.enable = true;

  # getaddrinfo IPv4 优先（RFC 6724 排序覆盖）：sing-box 屏蔽 v6（rules[4]）环境下，
  # 避免 root 服务（nix-daemon substituter 查询等）先试 v6 被 TLS 阶段 RST。
  # 生成 /etc/gai.conf：precedence ::ffff:0:0/96 100
  networking.getaddrinfo.precedence = {
    "::ffff:0:0/96" = 100;
  };

  time.timeZone = "Asia/Taipei";
  networking.timeServers = [                                                       
    "ntp.aliyun.com"                                                               
    "ntp1.aliyun.com"                                                              
    "ntp2.aliyun.com"                                                              
    "time1.cloud.tencent.com"                                                      
  ];

  # ---------- 国际化与 Locale ----------
  i18n.defaultLocale = "zh_TW.UTF-8";
  i18n.supportedLocales = [
    "zh_TW.UTF-8/UTF-8"
    "en_US.UTF-8/UTF-8"
  ];

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "zh_TW.UTF-8";
    LC_IDENTIFICATION = "zh_TW.UTF-8";
    LC_MEASUREMENT = "zh_TW.UTF-8";
    LC_MONETARY = "zh_TW.UTF-8";
    LC_NAME = "zh_TW.UTF-8";
    LC_NUMERIC = "zh_TW.UTF-8";
    LC_PAPER = "zh_TW.UTF-8";
    LC_TELEPHONE = "zh_TW.UTF-8";
    LC_TIME = "zh_TW.UTF-8";
  };

  # ---------- 输入法配置 ----------
  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5 = {
      waylandFrontend = true;
      addons = with pkgs; [
        (fcitx5-rime.override { rimeDataPkgs = [ rime-ice ]; })
        fcitx5-gtk
      ];
    };
  };

  # ---------- 字体配置 ----------
  fonts.packages = with pkgs; [
    maple-mono.NF-CN-unhinted
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-cjk-serif
    noto-fonts-color-emoji
  ];

  fonts.fontconfig.defaultFonts = {
    monospace = [ "MapleMono NF CN" "Noto Sans Mono CJK SC" ];
    sansSerif = [ "Noto Sans CJK SC" "Noto Sans" ];
    serif    = [ "Noto Serif CJK SC" "Noto Serif" ];
    emoji    = [ "Noto Color Emoji" ];
  };

  # ---------- 用户账户 ----------
  users.users."qings" = {
    isNormalUser = true;
    description = "qingshanblue";
    extraGroups = [ "networkmanager" "wheel" "seat" "tty" "input" "podman" "wireshark" "dialout" "plugdev"];
    shell = pkgs.zsh;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICqmCl4hD4e1vYIa7yCE30jpCSutMYJgEF6fiw8s26l6 "
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKBTik+UnY/ZAwXUBrQe903WrXWirnP3E52j7J1z2sxD "
    ];
  };
  services.udev = {
    packages = [ pkgs.libsigrok pkgs.openocd ];
    extraRules = ''
      SUBSYSTEM=="usb", ATTR{idVendor}=="faed", ATTR{idProduct}=="4870", MODE="0666", TAG+="uaccess"
      SUBSYSTEM=="hidraw", ATTRS{idVendor}=="faed", ATTRS{idProduct}=="4870", MODE="0666", TAG+="uaccess"
      SUBSYSTEM=="usbmon", GROUP="wireshark", MODE="0640"
    '';
  };
  # ---------- 垃圾回收与存储优化 ----------
  nix.optimise.automatic = true;
  nix.gc = {
    automatic = true;
    dates = "daily";
    options = "";
  };
  # 每次自动回收前只保留最近 5 代系统代数（"-" 前缀：失败不阻断 GC）
  systemd.services.nix-gc.serviceConfig.ExecStartPre = [
    "-${pkgs.nix}/bin/nix-env -p /nix/var/nix/profiles/system --delete-generations +5"
  ];

  # 系统服务环境变量 
  systemd.globalEnvironment = {
     http_proxy  = "http://127.0.0.1:20122";
     https_proxy = "http://127.0.0.1:20122";
     all_proxy   = "socks5://127.0.0.1:20122";
     no_proxy    = "localhost,127.0.0.1,::1";
  };
  
  # ---------- 系统软件包 ----------
  environment.systemPackages = with pkgs; [
    # Waydroid ARM 转译层安装工具
    (stdenv.mkDerivation {
      pname = "waydroid-script";
      version = "2026-01-05";
      src = fetchzip {
        url = "https://github.com/casualsnek/waydroid_script/archive/d5289cfd8929e86e7f0dc89ecadcef8b66930eec.tar.gz";
        sha256 = "sha256-zSHZlhHJHWZRE3I5pYWhD4o8aNpa8rTiEtl2qJTuRjw=";
      };
      nativeBuildInputs = [ makeWrapper ];
      installPhase = ''
        mkdir -p $out/share/waydroid-script $out/bin
        cp -r . $out/share/waydroid-script/
        makeWrapper ${lib.getExe (python3.withPackages (p: with p; [ requests tqdm inquirerpy ]))} \
          $out/bin/waydroid-script \
          --add-flags "$out/share/waydroid-script/main.py"
      '';
    })
    
    # Development
    git github-desktop yq android-tools nodejs typescript bun typescript-language-server
    clang clang-tools lldb cmake ninja gnumake bintools
    python3 pixi uv
    rustc cargo rust-analyzer clippy rustfmt
    go gopls delve golangci-lint
    bubblewrap socat ripgrep
    termius
    
    # System & Desktop
    dig mtr glib wget xdg-user-dirs busybox neovim kitty nemo
    # wl-copy/wl-paste: pi 在终端里选中即复制走的是 shell-out 到 wl-copy（kitty 自身的
    # ctrl+shift+c 依赖 kitty 侧选区，pi 开启鼠标跟踪(1000/1002/1006)后选区归 pi 管，
    # kitty 的快捷键自然失效）。没装 wl-clipboard 时 pi 会报
    # "Clipboard unavailable: install wl-clipboard"。walker/elephant 的剪贴板与此无关。
    wl-clipboard hardinfo2 playerctl
    # wayle / quickshell 已移除(quickshell 由 programs.dms-shell 模块自带,勿手装)
    elephant walker libnotify brightnessctl ddcutil
    dotnet-runtime
    # waybar / swaynotificationcenter 已于 2026-10 移除(配置已备份至 ~/Downloads/legacy-shells-backup-20261027.tar.gz)
    kdePackages.ark hyprpolkitagent hyprpaper hyprshot hyprpicker hyprlock
    hypridle hyprshutdown hyprsunset hyprsysteminfo hyprland-qt-support
    fastfetch qt6Packages.fcitx5-configtool mission-center
    adwaita-icon-theme papirus-icon-theme 
    # [已删除 better-control] 恢复时取消注释以下几行(含 LC_ALL 包装,修复 zh 下音量页无设备):
    # better-control parses pactl output by English field names (Name/Description);
    # under zh locale pactl emits Chinese keys, so the volume page shows no devices.
    # Force C.UTF-8 inside this app only.
    # (better-control.overrideAttrs (old: {
    # postFixup = (old.postFixup or "") + ''
    # wrapProgram $out/bin/better-control --set LC_ALL C.UTF-8
    # '';
    # }))
    pavucontrol blueman bluez-tools google-chrome firefox
    vscode.fhs celluloid swayimg steam-run
    ouch fd iptables ncdu smartmontools podman-compose kubectl
    
    # User Apps
    openlist
    #gui-for-singbox #YesPlayMusic
    scrcpy go-musicfox 
    qq telegram-desktop
    # WeChat 4.x 实测是 Wayland 原生（Qt6 wayland QPA，hyprctl clients 里 xwayland=false）：
    # 合成器的 1.6 它自己就吃到了（截图实测 UI 按 1.6 设备像素渲染，清晰且尺寸正确）。
    # 千万别给它补 QT_SCALE_FACTOR：Wayland 下只会把窗口逻辑尺寸乘 1.6、内容仍在左上角
    # 按原尺寸画（实测 factor=1.0/2.0 的绿色按钮包围盒完全一样 268x345px），
    # 结果是窗口空出一大块。若将来某个版本改回 X11 通道，再用 mkScaled 补 1.6。
    wechat
    wpsoffice-cn libreoffice podman-desktop gparted
    obsidian /* zotero */ kdePackages.okular
    ## 修复 HTTPS 下载报 "unable to get local issuer certificate (20)"：
    # rayburst 捆绑的预编译引擎 aria2-next（上游 Ubuntu CI 编译）把 CA 证书库，
    # 路径硬编码为 FHS 路径，NixOS 上不存在，导致 TLS 验证失败。
    # 应用侧无解：Rayburst 每次启动重写 engine/aria2.conf，且其 aria2 选项
    # 白名单（src/shared/aria2Options.json）不含 ca-certificate。
    # 故用 wrapper 给引擎追加命令行参数（命令行优先级高于 conf，免疫重写）。
    # 待 nixpkgs/rayburst 上游修复后可整体删除本 override。
    (rayburst.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ makeWrapper ];
      postFixup = (old.postFixup or "") + ''
        wrapProgram $out/bin/aria2-next \
          --add-flags "--ca-certificate=/etc/ssl/certs/ca-certificates.crt"
      '';
    }))

    # Engineering
    openocd stm32flash gcc-arm-embedded
    # KiCad 10 的“选择工程模板”对话框用 wxWebView(WebKitGTK) 渲染模板预览。
    # WebKit 的 DMA-BUF 渲染器会为该 toplevel 的 wl_surface 启用 linux-drm-syncobj
    # 显式同步，而 GTK3 随后用共享内存 wl_buffer 提交同一 surface 却没带 acquire
    # timeline；Hyprland 按协议报 no_acquire_point 并断开客户端，GDK3 收到断连后
    # 静默 _exit(1) —— 表现为“点任意模板后 KiCad 瞬间消失”（无 stderr、无 core）。
    # 规避：让 webview 退回软件渲染，预览仍然正常显示。
    # 待 WebKitGTK / GTK3 / NVIDIA egl-wayland 上游修复后，删除本 override、
    # 直接写回 `kicad` 即可。
    (kicad.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ makeWrapper ];
      postInstall = (old.postInstall or "") + ''
        for prog in kicad pcbnew eeschema gerbview pcb_calculator pl_editor; do
          wrapProgram "$out/bin/$prog" --set WEBKIT_DISABLE_DMABUF_RENDERER 1
        done
      '';
    }))
    # STM32CubeMX 是 Swing/AWT（XWayland）。Java2D 的 sun.java2d.uiScale 只支持整数，
    # 实测 1.6/1.5 都被截断成 1。只能在 1（太小）和 2（比 1.6 大 25%，但清晰）之间选 2；
    # 只作用于 CubeMX（以前是全局 _JAVA_OPTIONS，会顺带影响所有 JVM）。
    (mkScaled "stm32cubemx-scaled" stm32cubemx "stm32cubemx"
      ''--set _JAVA_OPTIONS "-Dsun.java2d.uiScale=2"'')
    ngspice simulide #bambu-studio
    freecad openscad # build123d 
    pulseview sigrok-cli sigrok-firmware-fx2lafw 
    
    # Games
    protonup-rs bottles olympus osu-lazer prismlauncher
    # HMC L 是 JavaFX（XWayland）。JavaFX 支持分数缩放：HMCL 会把 HMCL_UI_SCALE
    # 转成 glass.gtk.uiScale。实测 1.6 真的生效（日志 Screen 1: 2560x1440 @1.6x，
    # 逻辑 1600x900），字与控件都清晰。也接受 160% / 154dpi 写法。
    (mkScaled "hmcl-scaled" hmcl "hmcl" "--set HMCL_UI_SCALE 1.6")
    
    # Agents
    cc-switch codex claude-code pi-coding-agent
  ];

  # ---------- Nix-ld (用于运行预编译二进制) ----------
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      zlib zstd stdenv.cc.cc.lib glib libGL libxkbcommon fontconfig libxshmfence 
      freetype wayland libxcb-cursor libxcb-image libxcb-keysyms
      libxcb-render-util libxcb-wm libx11 libxext libxi libxrender fuse3
      libxrandr libxcursor libxcomposite libxdamage libxfixes libxcb dbus 
    ];
  };

  # ---------- 定时任务 ----------
  services.cron = {
    enable = true;
    systemCronJobs = [
      "00 01 * * * root /run/current-system/sw/bin/shutdown -h +3 \"System auto shutdown in 3 minutes...\""
    ];
  };

  # ---------- Shell 与提示符 ----------
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestions.enable = true;
    syntaxHighlighting.enable = true;
    
  };
  programs.starship.enable = true;

  # ---------- Flatpak 与 Portal ----------
  services.flatpak.enable = true;
  xdg.portal = {
    enable = true;
    extraPortals = [
      pkgs.xdg-desktop-portal-gtk
      pkgs.xdg-desktop-portal-hyprland
    ];
  };

  programs.appimage = {
  enable = true;
  binfmt = true;
  # 使用 override 添加额外的依赖包
  package = pkgs.appimage-run.override {
    extraPkgs = pkgs: with pkgs; [
      libepoxy libgpg-error
      # 可以继续添加其他缺失的库，如 python312 等
    ];
  };
};

  # ---------- Podman 容器虚拟化 ----------
  environment.etc."containers/registries.conf".text = ''
    unqualified-search-registries = ["docker.io"]
  '';
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
    defaultNetwork.settings.dns_enabled = true;
  };

  # ---------- 桌面环境 ----------
  # services.desktopManager.plasma6.enable = true;
  programs.hyprland = {
    enable = true;
    xwayland.enable = true;
    withUWSM = true;
  };

  # ---------- Sunshine  ----------
  services.sunshine = {
    enable = true;
    autoStart = false;
    capSysAdmin = false;
    openFirewall = true;
    settings.port = 47989;
  };

  programs.wireshark = {  
    enable = true;
    package = pkgs.wireshark;
    dumpcap.enable = true;
    usbmon.enable = true;
  };

  # ---------- Steam ----------
  # XWayland 在 force_zero_scaling 下自报 96dpi，Steam 就按 1x 渲染 → 界面偏小。
  # 实测（A/B：同一会话分别用 env GDK_SCALE=2 steam 启动，并确认该变量确实进了
  # steamwebhelper 进程）GDK_SCALE 能让整个客户端——包括内嵌 CEF 的 Web UI——放大。
  # 走的是 Chromium/CEF 的 GTK 集成（所以 Valve 自己的 .so 里 grep 不到这个字符串）。
  # 老的 `-forcedesktopscaling 1.6` 在 2025 之后的客户端里已失效（传了也认，
  # 但 steamwebhelper 不会拿到 --force-device-scale-factor），不再使用。
  # GTK 的 GDK_SCALE 只支持整数，没有 1.6：2x 比目标大 25%，但清晰、实现最简单。
  # 若想更接近 1.6，可再试 `--set GDK_DPI_SCALE 0.8`（CEF 部分不一定吃，需实测）。
  programs.steam = {
    enable = true;
    # 用 pkgs.steam 官方的 extraEnv 入口（会被写进 FHS 内的 profile，即环境变量），
    # 而不是 mkScaled：programs.steam 模块自己会对 package 调 .override{} 来补图形库，
    # symlinkJoin 出来的包没有 .override，会直接报 "attribute 'override' missing"。
    package = pkgs.steam.override { extraEnv = { GDK_SCALE = "2"; }; };
    remotePlay.openFirewall = true;
    dedicatedServer.openFirewall = true;
  };

  # ---------- 开发工具 ----------
  programs.direnv.enable = true;

  # ---------- 登录管理器 ----------
  services.displayManager = {
    sddm = {
      enable = true;
      wayland.enable = true;
    };
    defaultSession = "hyprland-uwsm";
    autoLogin = {
      enable = true;
      user = "qings";
    };
  };

  programs.dux-shell = {
    enable = true;
    systemd = {
      enable = true;             # Systemd service for auto-start
      restartIfChanged = true;   # Auto-restart dms.service when dms-shell changes
    };
  };

  # ---------- 系统服务 ----------
  security.polkit.enable = true;
  services.gvfs.enable = true;
  services.udisks2.enable = true;
  services.upower.enable = true;          
  services.elephant.enable = true;
  services.power-profiles-daemon.enable = true; # round-3: CPU 调度档(EPP),Super+Ctrl+P 切换经 powerprofilesctl 驱动
  # NixOS 单元默认注入窄 PATH(coreutils/findutils/grep/sed/systemd,无 sh 与 profile 目录),会遮蔽用户管理器的完整 PATH：
  # elephant 要用 sh 执行 .desktop 启动命令,拉起的应用也继承此 PATH,故整个替换为完整 profile 链 (elephant#69/#270)
  systemd.user.services.elephant.environment.PATH = pkgs.lib.mkForce "/run/wrappers/bin:/run/current-system/sw/bin:/etc/profiles/per-user/qings/bin:/home/qings/.nix-profile/bin:/home/qings/.local/share/flatpak/exports/bin:/var/lib/flatpak/exports/bin:${pkgs.bash}/bin";


  # ---------- 音频 ----------
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # ==============================================================
  # ---------- 图形与 NVIDIA 驱动 (最小化基准配置) ----------
  # ==============================================================
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
  
  nixpkgs.config.nvidia.acceptLicense = true;
  services.xserver.videoDrivers = [ "nvidia" ];
  # 2026-10-28 休眠黑屏修复实验：问题不在休眠基建（镜像写入/恢复均成功），
  # 而是唤醒后闭源模块(无GSP)没有恢复显示管线，Hyprland 输出变 0x0 黑屏。
  # 改用渠道 stock stable 包（= 同版本 595.104.02，flatpak 无感）+ open 内核模块 + GSP。
  # 回退：git -C /etc/nixos checkout configuration.nix && sudo -E nixos-rebuild switch --flake .#nixos
  hardware.nvidia = {
    open = true;                    # Ampere 官方主线，电源管理/挂起恢复修复都在这条线
    modesetting.enable = true;
    nvidiaSettings = true;
    powerManagement.enable = true;  # 休眠唤醒需要
    gsp.enable = true;              # open 模块必需 GSP 固件；stock 包自带，勿回退到手动 pin
    package = config.boot.kernelPackages.nvidiaPackages.stable;  # 锁定渠道内 = 595.104.02
  };
  # ==============================================================

  # ---------- Waydroid ----------
  virtualisation.waydroid = {
    enable = true;
    package = pkgs.waydroid-nftables;
  };

  # ---------- 网络与蓝牙 ----------
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  services.avahi = {
    enable = true;
    settings.publish = {
      "disable-publishing" = false;
      "disable-user-service-publishing" = false;
      "publish-addresses" = true;
    };
    # ... 其他选项保持不变
  };

  hardware.tuxedo-rs = {
    enable = true;
    tailor-gui.enable = true;
  };

  # ---------- 风扇控制：休眠恢复后重建 Uniwill EC 手动控制 ----------
  # S4 恢复会丢两份状态：tuxedo_io 的 fans_initialized 与 EC 0x0741 手动使能位
  # （uniwill_wmi probe 时写入）。需重载两模块并强制写一次转速，见 tuxedo-rs #180。
  systemd.services.tuxedo-fan-resume = {
    description = "Restore Uniwill EC fan control after sleep";
    after = [ "suspend.target" "hibernate.target" "hybrid-sleep.target" ];
    wantedBy = [ "suspend.target" "hibernate.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = let
        script = pkgs.writeShellScript "tuxedo-fan-resume" ''
          # SIGKILL 直接杀：优雅 stop 会触发 tailord 自身 SIGABRT + coredump，白耗 ~2s
          /run/current-system/sw/bin/systemctl kill -s SIGKILL tailord.service 2>/dev/null || true
          /run/current-system/sw/bin/systemctl stop tailord.service 2>/dev/null || true
          /run/current-system/sw/bin/modprobe -r tuxedo_io uniwill_wmi || true
          /run/current-system/sw/bin/modprobe uniwill_wmi
          /run/current-system/sw/bin/modprobe tuxedo_io
          /run/current-system/sw/bin/systemctl start tailord.service
          # 不再盲等 3s：轮询等待 tailord 的 DBus 方法可服务（实测首次调用会阻塞到 fan 初始化完成）
          # 每次调用限 2s 超时，成功即退；最多等 30s，超时则失败以便 systemd 标记
          for i in $(seq 1 60); do
            if /run/current-system/sw/bin/busctl call --timeout=2s com.tux.Tailor /com/tux/Tailor com.tux.Tailor.Fan OverrideSpeed yy 0 30 2>/dev/null \
               && /run/current-system/sw/bin/busctl call --timeout=2s com.tux.Tailor /com/tux/Tailor com.tux.Tailor.Fan OverrideSpeed yy 1 30 2>/dev/null; then
              exit 0
            fi
            /run/current-system/sw/bin/sleep 0.5
          done
          echo "tuxedo-fan-resume: tailord DBus not ready after 30s" >&2
          exit 1
        '';
      in [ "${script}" ];
    };
  };

  # ==============================================================
  # ---------- 环境变量 (清理为最小化) ----------
  # ==============================================================
  # 移除了所有 NVD_BACKEND、GBM_BACKEND 和 WLR_DRM_NO_ATOMIC 等覆盖。
  # 仅保留让 Electron 应用在 Wayland 下正常运行的基础变量。
  #
  # 缩放变量一律不设全局（GDK_SCALE / QT_SCALE_FACTOR / _JAVA_OPTIONS / Xft.dpi）：
  # 它们会进入 systemd user manager 的环境被所有程序继承；Wayland 原生程序会把它
  # 再乘在合成器 scale 1.6 之上（1.6x1.6=2.56 → FreeCAD/OpenSCAD 巨大）。
  # X11 程序在 environment.systemPackages 里用 mkScaled 逐个补（见各自的注释）。
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
  };
  environment.variables = {
    EDITOR = "nvim";
  };
  # ==============================================================

  # ---------- 合盖行为 ----------
  services.logind.settings = {
    Login = {
      IdleAction = "lock";
      IdleActionUSec = "10min";
      HandleLidSwitch = "ignore";
      HandleLidSwitchExternalPower = "ignore";
      HandleLidSwitchDocked = "ignore";
    };
  };

  # ---------- SSH 服务 ----------
  services.openssh = {
    enable = true;
    ports = [ 2222 ];
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
      PubkeyAuthentication = true;
    };
  };

  # ---------- WEBUI for SingBox ----------
  # webui 1.1.4 的内核身份校验(readlink /proc/PID/exe)与二进制 setcap 冲突,
  # 两个二进制都不能 setcap;TUN 所需权限由 ambient caps 提供并继承给内核子进程。
  systemd.services.webui-for-singbox = {
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      User = "qings";
      ExecStart = "/home/qings/.local/share/webui-for-singbox/webui.for.singbox";
      WorkingDirectory = "/home/qings";
      Restart = "on-failure";
      RestartSec = 3;
      AmbientCapabilities = [ "CAP_NET_ADMIN" "CAP_NET_RAW" ];
      CapabilityBoundingSet = [ "CAP_NET_ADMIN" "CAP_NET_RAW" ];
    };
  };


  programs.proxychains = {
    enable = true;
    proxies = {
      localProxy = {
        type = "socks5";
        host = "localhost";
        port = "20122";
      };
    };
  };

  # ---------- Tailscale 组网 ----------
  # 手机端装 Tailscale App 登同一账号，Moonlight 连本机 100.x.x.x
  services.tailscale = {
    enable = true;
    openFirewall = true;  # 放行 UDP 41641，提高打洞直连成功率
  };

  # ---------- 防火墙 ----------
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 2222 20122 ];
    allowedUDPPorts = [ 20122 ];
  };

  nixpkgs.config.allowUnfree = true;

  # ---------- Nix 设置与镜像源 ----------
  nix.settings = {
    substituters = [
      "https://mirrors.cernet.edu.cn/nix-channels/store"
      "https://cache.nixos.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHbD9b2j5Tum1L0A8qhcJ9wUpN4Lo2RnBS4a4s4O0="
    ];
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
    # 包留Wrapper导致的编译
    keep-derivations = true;
  };

  # ---------- 版本标识 -----------
  system.stateVersion = "26.05";
}
