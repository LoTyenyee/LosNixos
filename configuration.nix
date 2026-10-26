{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ./label-studio.nix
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

  boot.kernelPackages = pkgs.linuxPackages;
  boot.kernelParams = [ "resume=UUID=32a6a3c5-1ece-42cf-b802-9cb043a56e21" ];

  # ---------- 内核参数 ----------
  networking.hostName = "nixos";
  networking.networkmanager.enable = true;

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
    extraGroups = [ "networkmanager" "wheel" "seat" "tty" "input" "podman" "wireshark"];
    shell = pkgs.zsh;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICqmCl4hD4e1vYIa7yCE30jpCSutMYJgEF6fiw8s26l6 "
    ];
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
    gcc-arm-embedded clang lldb clang-tools cmake gnumake bintools
    python3 pixi uv
    rustc cargo rust-analyzer clippy rustfmt
    go gopls delve golangci-lint
    bubblewrap socat ripgrep
    
    # System & Desktop
    dig mtr glib wget xdg-user-dirs busybox neovim kitty nemo
    elephant walker libnotify wayle quickshell brightnessctl ddcutil
    # [已删除 waybar 相关] 恢复方法见 ~/.config/waybar/config.jsonc 顶部注释
    # waybar swaynotificationcenter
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
    ouch fd iptables ncdu smartmontools
    
    # User Apps
    openlist
    #gui-for-singbox #YesPlayMusic
    scrcpy go-musicfox 
    qq telegram-desktop
    # wechat 以 XWayland 运行，而 hyprland 设了 xwayland.force_zero_scaling = true，
    # 合成器不会替它缩放 → 只能自己套一层补 DPI。
    # 为什么不放全局（~/.config/environment.d/00-env.conf 与 hyprland.lua 均已清掉）：
    # QT_SCALE_FACTOR 在 Wayland 原生 Qt 程序上会乘在合成器 scale 之上（1.6 x 1.6），
    # OpenSCAD / FreeCAD 会被放大 1.6 倍。
    # 必须用 symlinkJoin 包住原包：只写 writeShellScriptBin 会丢掉原包的
    # share/applications/wechat.desktop 和图标，walker / 应用菜单里就搜不到微信。
    (symlinkJoin {
      name = "wechat-scaled";
      paths = [ wechat ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/wechat --set QT_SCALE_FACTOR 1.6 --set GDK_SCALE 2
      '';
    })
    wpsoffice-cn libreoffice podman-desktop gparted
    obsidian /* zotero */ kdePackages.okular
    ## 修复 HTTPS 下载报 "unable to get local issuer certificate (20)"：
    # rayburst 捆绑的预编译引擎 aria2-next（上游 Ubuntu CI 编译）把 CA 证书库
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
    stm32cubemx
    ngspice simulide #bambu-studio
    freecad openscad # sindricAD
    
    # Games
    protonup-rs bottles olympus hmcl osu-lazer prismlauncher
    
    # Agents
    cc-switch codex claude-code pi-coding-agent
  ];

  # ---------- Nix-ld (用于运行预编译二进制) ----------
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      zlib zstd stdenv.cc.cc.lib glib libGL libxkbcommon fontconfig libxshmfence 
      freetype wayland libxcb-cursor libxcb-image libxcb-keysyms
      libxcb-render-util libxcb-wm libx11 libxext libxi libxrender fuse2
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
      libepoxy
      # 可以继续添加其他缺失的库，如 python312 等
    ];
  };
};

  # ---------- Podman 容器虚拟化 ----------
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
    package = pkgs.wireshark;
    enable = true;
    # dumpcap.enable = true;
    # usbmon.enable = false;
  };

  # ---------- Steam ----------
  programs.steam = {
    enable = true;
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
  hardware.nvidia = {
    open = false;
    modesetting.enable = true;
    nvidiaSettings = true;
    powerManagement.enable = true;  # 休眠唤醒需要
    gsp.enable = false;   # 新增：手动指定版本的驱动不带 GSP 固件
    package = config.boot.kernelPackages.nvidiaPackages.mkDriver {
      version = "595.104.02";
      sha256_64bit = "sha256-5CHCAuTHn1jDx/MWG75xRU67PYiTb4ggWg4yfNBMWco=";        # 换成 prefetch 得到的哈希
      settingsSha256 = "sha256-4Kxro6tvI5aX4nu2RspgyBsW+Jq3/VYjSAS5UGdzTCU=";      # 先占位，报错后按提示换成真实值
      persistencedSha256 = "sha256-4Kxro6tvI5aX4nu2RspgyBsW+Jq3/VYjSAS5UGdzTCU=";  # 同上
    };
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
          /run/current-system/sw/bin/systemctl stop tailord.service || true
          /run/current-system/sw/bin/modprobe -r tuxedo_io uniwill_wmi || true
          /run/current-system/sw/bin/modprobe uniwill_wmi
          /run/current-system/sw/bin/modprobe tuxedo_io
          /run/current-system/sw/bin/systemctl start tailord.service
          /run/current-system/sw/bin/sleep 3
          /run/current-system/sw/bin/busctl call com.tux.Tailor /com/tux/Tailor com.tux.Tailor.Fan OverrideSpeed yy 0 30
          /run/current-system/sw/bin/busctl call com.tux.Tailor /com/tux/Tailor com.tux.Tailor.Fan OverrideSpeed yy 1 30
        '';
      in [ "${script}" ];
    };
  };

  # ==============================================================
  # ---------- 环境变量 (清理为最小化) ----------
  # ==============================================================
  # 移除了所有 NVD_BACKEND、GBM_BACKEND 和 WLR_DRM_NO_ATOMIC 等覆盖。
  # 仅保留让 Electron 应用在 Wayland 下正常运行的基础变量。
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
  };
  environment.variables = {
    _JAVA_OPTIONS = "-Dsun.java2d.uiScale=2"; # int only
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
