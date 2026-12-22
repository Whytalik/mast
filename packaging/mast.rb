# Homebrew formula. Lives in the tap repository (Whytalik/homebrew-tap, Formula/mast.rb);
# on each release update `url` and `sha256`.
class Mast < Formula
  desc "Work breaks, blocked sites and apps, and a night time that puts apps to sleep"
  homepage "https://github.com/Whytalik/mast"
  url "https://github.com/Whytalik/mast/archive/refs/tags/v1.0.0.tar.gz"
  sha256 "0e2f510c00eaafd3342dc2389b92d52f81ab2291d80745bc25a81824a399c6b0"
  license "MIT"

  depends_on macos: :sonoma

  def install
    system "./scripts/build.sh"
    libexec.install "build", "Resources", "scripts"
    (bin/"mast-setup").write <<~SH
      #!/bin/bash
      case "$1" in
        install|uninstall) exec "#{opt_libexec}/scripts/$1.sh" ;;
        *) echo "Usage: mast-setup install|uninstall"; exit 1 ;;
      esac
    SH
  end

  def caveats
    <<~EOS
      Finish the installation (asks for the administrator password):
        mast-setup install

      Run it again after every `brew upgrade mast`.
      Before `brew uninstall mast`, run:
        mast-setup uninstall
    EOS
  end

  test do
    assert_match "Usage", shell_output("#{bin}/mast-setup", 1)
  end
end
