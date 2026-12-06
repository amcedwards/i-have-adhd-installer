# Cloud environment setup script. Paste into the environment's Setup script field.
# The installer repo is cloned next to the session's other repos before this runs.
# Runs as root in the directory that holds the checkouts.
if [ -f i-have-adhd-installer/install.sh ]; then
  sh i-have-adhd-installer/install.sh || true
else
  echo "i-have-adhd: i-have-adhd-installer is not attached to this environment; skipping install" >&2
fi
