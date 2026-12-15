# frozen_string_literal: true

require_relative "../fun_ci"
require_relative "cli_help"
require_relative "cli_command_help"
require_relative "command_handler"
require_relative "pipeline/trigger_params"
require_relative "persistence/state_dir"

module FunCi
  class Cli
    # Each command, and the CommandHandler method that runs it.
    COMMANDS = {
      "trigger" => :trigger, "console" => :console, "init" => :init, "install-hooks" => :install_hooks,
      "check" => :check, "prune" => :prune, "extract" => :extract,
      "status" => :agent, "runs" => :agent, "wait" => :agent, "events" => :agent, "why" => :agent,
      "jobs" => :agent, "cancel" => :agent
    }.freeze

    def self.default_db_dir = Persistence::StateDir.path(ENV)

    def self.run(args, io: Pipeline::Io.new, handlers: {}, db_dir: default_db_dir)
      new(io: io, handlers: handlers, db_dir: db_dir).run(args)
    end

    def initialize(io:, handlers:, db_dir:)
      @io = io
      @db_dir = db_dir
      @handlers = handlers
    end

    def run(args)
      name, *rest = args
      return CliHelp.help(@io.stdout) if %w[-h --help].include?(name)
      return CliHelp.version(@io.stdout) if name == "--version"
      return unknown_command(name) unless COMMANDS.key?(name)
      return CliCommandHelp.help(@io.stdout, name) if CliCommandHelp.asked?(rest)

      dispatch(name, rest)
    end

    private

    def dispatch(name, args)
      return @handlers[name].call(args) if @handlers.key?(name)

      CommandHandler.new(name, io: @io, db_dir: @db_dir).public_send(COMMANDS.fetch(name), args)
    end

    def unknown_command(name)
      @io.stderr.puts "fun-ci: unknown command '#{name}'", "" if name
      @io.stderr.puts "Usage: fun-ci <command> [options]", "", "Run 'fun-ci --help' for available commands."
      1
    end
  end
end
