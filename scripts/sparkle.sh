# Fetches Sparkle, which installs updates, and sets SPARKLE to its folder. Used with "source" from the project folder.
# The checksum makes sure it is always exactly this copy.
SPARKLE_VERSION=2.11.1
SPARKLE_SHA256=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
SPARKLE="$PWD/.build/Sparkle-$SPARKLE_VERSION"
if [ ! -d "$SPARKLE/Sparkle.framework" ]; then
  mkdir -p "$SPARKLE"
  curl -fsSL --retry 3 -o "$SPARKLE.tar.xz" "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz"
  echo "$SPARKLE_SHA256  $SPARKLE.tar.xz" | shasum -a 256 -c - >/dev/null || { echo "The Sparkle download isn't the expected file."; rm -rf "$SPARKLE" "$SPARKLE.tar.xz"; exit 1; }
  tar xJf "$SPARKLE.tar.xz" -C "$SPARKLE"
  rm "$SPARKLE.tar.xz"
fi
