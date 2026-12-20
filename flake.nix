{
  description = "A simple NixOS flake";

  inputs = {
    # NixOS 官方软件源，这里使用镜像
    #
    # 主体：稳定版频道。系统底座（systemd、内核、glibc、nvidia 驱动等）全部跟这里走，
    # 半个月一次的稳定版小版本更新（nixos-26.11 -> 26.11.x）即可，不追不稳定分支。
    nixpkgs.url = "tarball+https://mirrors.cernet.edu.cn/nix-channels/nixos-26.11/nixexprs.tar.xz";

    # 追新：不稳定分支，只供个别需要追新的应用按需取用（见下方 pkgs.unstable.*）。
    # 不参与系统底座；升级节奏由 nix flake update nixpkgs-unstable 单独控制。
    nixpkgs-unstable.url = "tarball+https://mirrors.cernet.edu.cn/nix-channels/nixos-unstable/nixexprs.tar.xz";

    # 个人 flake 软件合集（本地路径：未 push 的 LosFlake 提交直接生效，方便追新试用；
    # 如需锁定远程版本，push 后改回 "github:LoTyenyee/LosFlake" 即可）
    LosFlake.url = "path:/home/qings/Projects/LosFlake";
    # LosFlake 自身是按 nixos-unstable 写的，所以跟随 unstable 输入；
    # 这样既不额外拉取 nixpkgs，又保证其打包脚本用到的 nixpkgs helper 都存在。
    LosFlake.inputs.nixpkgs.follows = "nixpkgs-unstable";

    # magpie 官方版本源（官方 flake 直接包装签名 release 二进制，随 release 更新）
    magpie.url = "github:yetone/magpie-releases";
    magpie.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, ... }@inputs: {
    nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
      # 把全部 flake inputs 传给模块，供各模块按需引用外部包
      specialArgs = { inherit inputs; };
      modules = [
        # 硬件配置底座
        ./hardware-configuration.nix

        # 聚合配置入口（包含所有子模块）
        ./modules/configuration.nix

        # unstable 软件包出口：pkgs.unstable.<name>
        # 与主 nixpkgs 共用同一份 config（allowUnfree、nvidia.acceptLicense 等），
        # 因此 pkgs.unstable.* 也自动继承这些许可设置。
        ({ ... }: {
          nixpkgs.overlays = [
            (final: prev: {
              unstable = import inputs.nixpkgs-unstable {
                system = prev.stdenv.hostPlatform.system;
                config = prev.config;
              };
            })
          ];
        })

        # 版本标识 stateVersion（勿随意修改）
        { system.stateVersion = "26.05"; }
      ];
    };
  };
}
