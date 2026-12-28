# Cangjie development environment

On Linux, enter the shared development shell from the repository root:

```sh
nix develop
```

The shell includes `cjc` and `cjpm` without `stdx`, alongside Viper.
The C++ prototype still needs `CANGJIE_HOME` to point to a compiler build with matching headers and `libcangjie-lsp.so`.

```sh
cjc --version
cjpm --version
```
