{
  description = "A simple NixOS flake";

  inputs = {
    # NixOS 官方软件源，这里使用镜像
    nixpkgs.url = "tarball+https://mirrors.cernet.edu.cn/nix-channels/nixos-unstable/nixexprs.tar.xz";

    # 个人 flake 软件合集（本地路径：未 push 的 LosFlake 提交直接生效，方便追新试用；
    # 如需锁定远程版本，push 后改回 "github:LoTyenyee/LosFlake" 即可）
    LosFlake.url = "path:/home/qings/Projects/LosFlake";
    # 复用系统 nixpkgs，避免二次拉取与 GitHub API 限流
    LosFlake.inputs.nixpkgs.follows = "nixpkgs";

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

        # 版本标识 stateVersion（勿随意修改）
        { system.stateVersion = "26.05"; }
      ];
    };
  };
}
