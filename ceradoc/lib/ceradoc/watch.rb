# frozen_string_literal: true

module Ceradoc
  # Incremental re-conversion of changed documents and their includers on
  # save (#716): the `ceradoc watch` backend.
  #
  # A session polls the mtimes of the files a set of globs matches —
  # stdlib only, no filesystem events and no new dependency — debounces a
  # burst of saves into one pass, and on each pass rebuilds exactly what
  # the saves invalidated. That set is never the changed files alone: a
  # saved file is pulled into every document that includes it, so the
  # pass rebuilds the changed files plus their transitive includers, the
  # reparse set {Ceradoc::Incremental.plan} computes over the
  # {SourceGraph} include graph — and nothing else. An untouched subtree
  # costs one stat per file per sweep.
  #
  # Three pieces, one per file: {Poller} owns change detection, {Builder}
  # owns one pass (plan, convert through the CLI's own `convert` code
  # path, write the outputs, lint, format check) and {Session} owns the
  # loop. Time is injected (`clock:` / `sleeper:`), so a spec drives
  # passes without sleeping.
  #
  # @example One pass over a docs tree (CI / pre-commit)
  #   result = Ceradoc::Watch.run_once(['docs/**/*.adoc'], to: :html,
  #                                    output_dir: 'build', lint: true)
  #   result.rebuilt            # => the files converted, in order
  #   result.failed?('error')   # => the --fail-on gate
  #
  # @example Watching until stopped (Ctrl-C at the CLI, `stop:` here)
  #   Ceradoc::Watch.run(['docs/**/*.adoc'], to: :html, output_dir: 'build') do |result|
  #     puts result.rebuilt
  #   end
  module Watch
    autoload :Options, "#{__dir__}/watch/options"
    autoload :Poller, "#{__dir__}/watch/poller"
    autoload :Builder, "#{__dir__}/watch/builder"
    autoload :Session, "#{__dir__}/watch/session"
    autoload :Result, "#{__dir__}/watch/result"
    autoload :Output, "#{__dir__}/watch/output"
    autoload :Failure, "#{__dir__}/watch/failure"
    autoload :Command, "#{__dir__}/watch/command"

    class << self
      # The clock a session reads: monotonic, so a wall-clock change
      # never stalls or shortens a debounce window.
      #
      # @return [Float] seconds
      def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      # The default sleeper; a spec injects its own.
      #
      # @param seconds [Float]
      def sleep_for(seconds) = sleep(seconds)

      # Watch +globs+ until +stop+ returns true or the process is
      # interrupted, rebuilding incrementally on every save. The block,
      # when given, receives each pass's {Result} as it completes.
      #
      # @param globs [String, Array<String>] the watched globs
      # @param keywords [Hash] {Options} keywords, plus `clock:`,
      #   `sleeper:`, `context:`, `passes:` and `stop:`
      # @return [Array<Result>] every pass, the cold build first
      def run(globs, **keywords, &)
        session = Session.new(globs, **keywords.except(:passes, :stop))
        session.run(passes: keywords[:passes], stop: keywords[:stop], &)
      end

      # One cold pass over everything the globs match: the `--once`
      # spelling, for CI and pre-commit.
      #
      # @param globs [String, Array<String>] the watched globs
      # @param keywords [Hash] {Options} keywords, plus `clock:` and `context:`
      # @return [Result]
      def run_once(globs, **keywords)
        Session.new(globs, **keywords).run_once
      end
    end
  end
end
