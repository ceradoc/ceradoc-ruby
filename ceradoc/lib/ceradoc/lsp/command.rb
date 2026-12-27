# frozen_string_literal: true

require 'thor'

module Ceradoc
  module Lsp
    # The `ceradoc lsp` command (#710) as a registered Thor::Group, so the
    # CLI class declares it in one line — its Metrics/ClassLength budget
    # is full, and every other command is declared there in place.
    #
    # The group's single task runs the server on stdio; the process exits
    # 1 when the client ended the session without a `shutdown` request
    # and 0 otherwise ({Server#run}).
    class Command < Thor::Group
      desc 'Run the Language Server Protocol server on stdio (#710)'

      def start
        exit 1 unless Server.new.run.zero?
      end
    end
  end
end
