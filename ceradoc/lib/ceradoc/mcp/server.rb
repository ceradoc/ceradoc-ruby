# frozen_string_literal: true

module Ceradoc
  module Mcp
    # The stdio MCP server (#709).
    #
    # Reads newline-delimited JSON-RPC 2.0 from +input+ and writes one
    # reply line per request to +output+ (the MCP stdio transport). The
    # loop serves `initialize`, `notifications/initialized`, `ping`,
    # `tools/list`, `tools/call`, `resources/list`, `resources/read`,
    # `resources/templates/list`, `prompts/list` and `prompts/get`;
    # anything else gets the proper JSON-RPC error envelope and the loop
    # keeps reading:
    #
    #   -32700  a line that is not JSON (Parse error)
    #   -32600  a message that is not a JSON-RPC 2.0 request object
    #   -32601  an unknown method (Method not found)
    #   -32602  tools/call or prompts/get params or arguments that do not
    #           match the schema, or an unknown prompt
    #   -32603  an unexpected server fault
    #
    # A resource read of an unknown URI, a missing docs page or a path
    # outside the allowed roots answers -32002 Resource not found.
    #
    # A tool failing on the document (a parse error, an unsupported
    # format) is not a protocol error: the call answers with an `isError`
    # result carrying a readable message. A message without an `id` — and
    # any `notifications/*` method — is a notification and never gets a
    # reply. No input can crash the loop.
    class Server
      # Protocol revisions the server can speak, newest first.
      SUPPORTED_VERSIONS = %w[2025-06-18 2025-03-26 2024-11-05].freeze

      # @param input [IO] message stream, $stdin by default
      # @param output [IO] reply stream, $stdout by default
      # @param roots [Array<String>, nil] directories `ceradoc://document/`
      #   reads are confined to; the working directory by default
      def initialize(input: $stdin, output: $stdout, roots: nil)
        @input = input
        @output = output
        @roots = roots
      end

      # Serve every line of the input, in order, until it is exhausted.
      def run
        @input.each_line { |line| handle_line(line) }
      end

      # Read one message line and answer it. Public so a caller can drive
      # the protocol message by message; {#run} only adds the line reading.
      #
      # @param line [String] one newline-terminated JSON-RPC message
      def handle_line(line)
        return if line.strip.empty?

        response = respond(line)
        write(response) if response
      rescue StandardError => e
        write(error_response(nil, INTERNAL_ERROR, error_message(e)))
      end

      private

      # The reply envelope for one input line, or nil when the line is a
      # notification (no reply) or blank.
      def respond(line)
        message = JSON.parse(line)
        return error_response(nil, INVALID_REQUEST, 'Invalid Request') unless message.is_a?(Hash)

        request = message.key?('id')
        id = message['id']
        method = message['method']

        unless message['jsonrpc'] == '2.0' && method.is_a?(String)
          return request ? error_response(id, INVALID_REQUEST, 'Invalid Request') : nil
        end

        # notifications/* are one-way by definition: process nothing, reply nothing.
        return if method.start_with?('notifications/')

        params = message['params']
        params = {} if params.nil?
        unless params.is_a?(Hash)
          return request ? error_response(id, INVALID_PARAMS, 'params must be an object') : nil
        end

        result = dispatch(method, params)
        request ? result_response(id, result) : nil
      rescue JSON::ParserError => e
        error_response(nil, PARSE_ERROR, "Parse error: #{e.message}")
      rescue ProtocolError => e
        request ? error_response(id, e.code, e.message) : nil
      rescue StandardError => e
        request ? error_response(id, INTERNAL_ERROR, error_message(e)) : nil
      end

      def dispatch(method, params)
        case method
        when 'initialize' then initialize_result(params)
        when 'ping' then {}
        when 'tools/list' then { 'tools' => Tools.definitions }
        when 'tools/call' then call_tool(params)
        when 'resources/list' then { 'resources' => Resources.definitions }
        when 'resources/templates/list' then { 'resourceTemplates' => Resources.templates }
        when 'resources/read' then read_resource(params)
        when 'prompts/list' then { 'prompts' => Prompts.definitions }
        when 'prompts/get' then get_prompt(params)
        else raise ProtocolError.new(METHOD_NOT_FOUND, "Method not found: #{method}")
        end
      end

      def initialize_result(params)
        {
          'protocolVersion' => negotiate_version(params['protocolVersion']),
          'capabilities' => { 'tools' => {}, 'resources' => {}, 'prompts' => {} },
          'serverInfo' => { 'name' => SERVER_NAME, 'version' => Ceradoc::VERSION }
        }
      end

      # The client's requested revision when this server speaks it, else
      # the revision the server speaks.
      def negotiate_version(requested)
        SUPPORTED_VERSIONS.include?(requested) ? requested : PROTOCOL_VERSION
      end

      # `tools/call`: an unknown tool or a tool failing on the document
      # is a tool-level error result (`isError: true`); malformed call
      # parameters or arguments are the JSON-RPC -32602 Invalid params.
      def call_tool(params)
        name = params['name']
        raise InvalidParams, 'tools/call requires a string "name"' unless name.is_a?(String)

        tool_class = Tools.find(name)
        return tool_result("Unknown tool: #{name}", error: true) unless tool_class

        arguments = params['arguments']
        arguments = {} if arguments.nil?
        raise InvalidParams, 'tools/call "arguments" must be an object' unless arguments.is_a?(Hash)

        tool_result(tool_class.new.call(arguments))
      rescue InvalidParams
        raise
      rescue StandardError => e
        tool_result(error_message(e), error: true)
      end

      # The tool result envelope: one text content block per entry of
      # +text+ (a tool answers with a String for one block, an Array of
      # strings for several — a human summary line, then the report).
      def tool_result(text, error: false)
        {
          'content' => Array(text).map { |part| { 'type' => 'text', 'text' => part.to_s } },
          'isError' => error
        }
      end

      # `resources/read`: the contents entry for one URI; an unknown URI
      # is the JSON-RPC -32002 Resource not found error.
      def read_resource(params)
        uri = params['uri']
        raise InvalidParams, 'resources/read requires a string "uri"' unless uri.is_a?(String)

        { 'contents' => [Resources.read(uri, roots: @roots)] }
      end

      # `prompts/get`: an unknown prompt or a missing/mistyped argument
      # is the JSON-RPC -32602 Invalid params error.
      def get_prompt(params)
        name = params['name']
        raise InvalidParams, 'prompts/get requires a string "name"' unless name.is_a?(String)

        prompt_class = Prompts.find(name)
        raise InvalidParams, "Unknown prompt: #{name}" unless prompt_class

        arguments = params['arguments']
        arguments = {} if arguments.nil?
        raise InvalidParams, 'prompts/get "arguments" must be an object' unless arguments.is_a?(Hash)

        prompt_class.new.call(arguments)
      end

      def result_response(id, result)
        { 'jsonrpc' => '2.0', 'id' => id, 'result' => result }
      end

      def error_response(id, code, message)
        {
          'jsonrpc' => '2.0',
          'id' => id,
          'error' => { 'code' => code, 'message' => message }
        }
      end

      def error_message(error)
        "#{error.class.name.split('::').last}: #{error.message}"
      end

      def write(payload)
        @output.puts(JSON.generate(payload))
        @output.flush
      end
    end
  end
end
