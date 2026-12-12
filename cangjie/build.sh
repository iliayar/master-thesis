FLAGS="--debug-macro --import-path out -Woff all -Lout -g -j1"

[ -d out ] && rm -rf out
mkdir -p out

cjc $FLAGS formal.cj --compile-macro -o out
cjc $FLAGS test.cj --output-type=exe -o main

