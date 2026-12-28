# Cangjie development environment

On Linux, enter the shared development shell from the repository root:

```sh
nix develop
```

The shell sets `CANGJIE_HOME` to the packaged SDK (`cjc` and `cjpm`, without `stdx`) alongside Viper.
The SDK lacks C++ headers, so the prototype uses `../Cangjie/cangjie_compiler/output` relative to the repository root.
For another compiler build, run `make -C prototype CANGJIE_HOME=/path/to/compiler/output`.

```sh
cjc --version
cjpm --version
```
