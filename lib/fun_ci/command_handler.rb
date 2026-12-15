# frozen_string_literal: true

require_relative "persistence/state_dir"
require_relative "setup/commands"

module FunCi
  # Runs one command of `fun-ci`, the command named by `name`. Each method
  # requires its own command's code as it runs, apart from the setup
  # commands', which this file loads.
  class CommandHandler
    def initialize(name, io:, db_dir:)
      @name = name
      @io = io
      @db_dir = db_dir
    end

    # The mutation lane has loaded these files before it mutates, so it can't
    # see a lazy require go missing (here, in console, agent and prune); the
    # process tests that run these commands load the files unmutated.
    def trigger(args)
      require_relative "pipeline/trigger" # mutineer:disable-line statement_removal
      require_relative "persistence/pipeline_recorder" # mutineer:disable-line statement_removal
      Pipeline::Trigger.run_from_args(args, io: @io, recorder: Persistence::DbRecorder.new(database))
    end

    # Only `console` needs the renderer, so only it fails without one.
    def console(_args)
      require_relative "console/launcher" # mutineer:disable-line statement_removal
      require_relative "console/renderer_lookup" # mutineer:disable-line statement_removal
      launch_console(Console::RendererLookup.default.path)
    rescue Console::RendererLookup::Missing => e
      @io.stderr.puts e.message
      1
    end

    def agent(args)
      require_relative "agent/commands" # mutineer:disable-line statement_removal
      db = database
      Agent::Commands.run(@name, args, agent_context(db))
    ensure
      db&.close
    end

    def init(args) = setup_commands.init(args)
    def install_hooks(args) = setup_commands.install_hooks(args)
    def check(args) = setup_commands.check(args)

    def extract(args)
      require_relative "evidence/extract_command"
      Evidence::ExtractCommand.new(Dir.pwd, @io).run(args)
    end

    def prune(args)
      require_relative "leftovers/prune_command" # mutineer:disable-line statement_removal
      Leftovers::PruneCommand.new(io: @io, state_dir: @db_dir, project_dir: Dir.pwd).run(args)
    end

    private

    def launch_console(renderer)
      db = database
      Console::Launcher.run(renderer: renderer, db: db, project_dir: Dir.pwd, stderr: @io.stderr)
    ensure
      db&.close
    end

    def agent_context(db)
      Agent::Context.new(db: db, git: Agent::Git.new(Dir.pwd), io: @io, clock: Agent::SystemClock.new,
                         pipeline: Agent::LivePipeline.new(Dir.pwd), trunk: Trunk::Local.new(Dir.pwd))
    end

    def setup_commands = Setup::Commands.new(Dir.pwd, @io.stdout)

    def database
      Persistence::StateDir.prepare(@db_dir)
      db = Persistence::Database.connection(File.join(@db_dir, Persistence::StateDir::DATABASE))
      Persistence::Database.migrate!(db)
      db
    end
  end
end
