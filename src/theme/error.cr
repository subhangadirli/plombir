module Plombir
  module Theme
    # Raised when a theme cannot be resolved, fetched, parsed, or managed.
    # Messages follow the 4-part error contract (`agents.md §7`).
    class Error < Exception
    end
  end
end
