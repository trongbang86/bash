export SDKMAN_DIR=$(brew --prefix sdkman-cli)/libexec
[[ -s "${SDKMAN_DIR}/bin/sdkman-init.sh" ]] && source "${SDKMAN_DIR}/bin/sdkman-init.sh"

function sdk.java.8()  { sdk use java 8.0.302-zulu; }
function sdk.java.11() { sdk use java 11.0.12-zulu; }
function sdk.java.17() { sdk use java 17.0.14-zulu; }
function sdk.java.20() { sdk use java 20.0.2-zulu; }
function sdk.java.21() { sdk use java 21-zulu; }
function sdk.java.25() { sdk use java 25-zulu; }

function sdk.scala.3.5.2() { sdk use scala 3.5.2; }

function sdk.kotlin.2.1.21() {
  sdk use kotlin 2.1.21
  kotlinc -version
}
function sdk.kotlin.1.9.25() {
  sdk use kotlin 1.9.25   # one-time install: sdk install kotlin 1.9.25
  kotlinc -version
}
