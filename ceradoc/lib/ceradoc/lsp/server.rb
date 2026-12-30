# frozen_string_literal: true

require 'json'

module Ceradoc
  module Lsp
    # The stdio Language Server Protocol 3.17 server (#710), `ceradoc lsp`.
    #
    # Reads Content-Length-framed JSON-RPC 2.0 from +input+ and writes
    # framed replies and notifications to +output+ ({Framing}). The
    # methods, and what each answers from:
    #
    #   initialize                    capabilities: full text sync,
    #                                 formatting, document symbols
    #   initialized, exit, shutdown   the handshake and lifecycle
    #   textDocument/didOpen          stores the document, publishes its
    #   textDocument/didChange          lint findings (the format's rule
    #   textDocument/didSave            set through {Ceradoc::Lint} and
    #   textDocument/didClose           the lint LSP channel)
    #   textDocument/formatting       one whole-document TextEdit from
    #                                 {Ceradoc::Formatter}, or [] when
    #                                 already canonical
    #   textDocument/documentSymbol   the section outline ({Symbols})
    #   textDocument/definition       where the anchor or xref under the
    #                                 cursor leads ({Workspace})
    #   textDocument/documentLink     the includes, images and local links
    #                                 of a document ({Workspace})
    #   textDocument/references       the xrefs pointing at an anchor
    #                                 across the workspace ({Workspace})
    #   textDocument/prepareRename    the anchor under the cursor and its
    #                                 placeholder ({Workspace})
    #   textDocument/rename           anchor and xref edits as a
    #                                 WorkspaceEdit ({Workspace})
    #   textDocument/codeAction       quick fixes: the formatter diff and
    #                                 any lint rule fix ({Ceradoc::Lint})
    #
    # An unknown method answers -32601; a params object that does not
    # match the method's model answers -32602; a frame that is not JSON
    # answers -32700; a handler fault answers -32603. A notification
    # never gets a reply, so a handler fault there is logged and the
    # loop keeps serving. The server is synchronous: the lint, formatter
    # and outline calls are fast on editor-sized documents.
    class Server
      # One protocol method: the model its `params` object parses into
      # (nil when the params are ignored), the handler that answers it
      # (a public method on this server), and — for a request — the
      # reply envelope model that carries the handler's result. A nil
      # +response+ marks a notification: one-way, never replied to.
      Handler = Struct.new(:params, :handler, :response, keyword_init: true)

      # The protocol methods, by LSP method name.
      METHODS = {
        'initialize' => Handler.new(handler: :handle_initialize,
                                    response: Protocol::InitializeResponse),
        'initialized' => Handler.new(handler: :handle_initialized),
        'shutdown' => Handler.new(handler: :handle_shutdown,
                                  response: Protocol::NullResultResponse),
        'exit' => Handler.new(handler: :handle_exit),
        'textDocument/didOpen' => Handler.new(params: Protocol::DidOpenParams,
                                              handler: :handle_did_open),
        'textDocument/didChange' => Handler.new(params: Protocol::DidChangeParams,
                                                handler: :handle_did_change),
        'textDocument/didSave' => Handler.new(params: Protocol::TextDocumentParams,
                                              handler: :handle_did_save),
        'textDocument/didClose' => Handler.new(params: Protocol::TextDocumentParams,
                                               handler: :handle_did_close),
        'textDocument/formatting' => Handler.new(params: Protocol::TextDocumentParams,
                                                 handler: :handle_formatting,
                                                 response: Protocol::TextEditsResponse),
        'textDocument/documentSymbol' => Handler.new(params: Protocol::TextDocumentParams,
                                                     handler: :handle_document_symbol,
                                                     response: Protocol::DocumentSymbolsResponse),
        'textDocument/definition' => Handler.new(params: Protocol::TextDocumentPositionParams,
                                                 handler: :handle_definition,
                                                 response: Protocol::LocationResponse),
        'textDocument/documentLink' => Handler.new(params: Protocol::TextDocumentParams,
                                                   handler: :handle_document_link,
                                                   response: Protocol::DocumentLinksResponse),
        'textDocument/references' => Handler.new(params: Protocol::ReferencesParams,
                                                 handler: :handle_references,
                                                 response: Protocol::LocationsResponse),
        'textDocument/prepareRename' => Handler.new(params: Protocol::TextDocumentPositionParams,
                                                    handler: :handle_prepare_rename,
                                                    response: Protocol::PrepareRenameResponse),
        'textDocument/rename' => Handler.new(params: Protocol::RenameParams,
                                             handler: :handle_rename,
                                             response: Protocol::RenameResponse),
        'textDocument/codeAction' => Handler.new(params: Protocol::CodeActionParams,
                                                 handler: :handle_code_action,
                                                 response: Protocol::CodeActionsResponse)
      }.freeze

      # @param input [IO] framed message stream, $stdin by default
      # @param output [IO] framed reply stream, $stdout by default
      # @param channel [Ceradoc::Lint::Channel::Lsp] the diagnostics
      #   emitter (the lint channel's own translation)
      def initialize(input: $stdin, output: $stdout, channel: nil)
        @framing = Framing.new(input: input, output: output)
        @store = DocumentStore.new
        @channel = channel || Ceradoc::Lint::Channel::Lsp.new
        @shutdown = false
        @stop = false
      end

      # Serve frames until `exit` or the end of the input. Returns the
      # process exit status the protocol asks for: 0 after a `shutdown`
      # request, 1 when the client ended the session without one.
      #
      # @return [Integer]
      def run
        @framing.each_frame do |body|
          handle_frame(body)
          break if @stop
        end
        @shutdown ? 0 : 1
      end

      # Handle one frame body — the JSON text between the framing
      # headers. Public so a caller can drive the protocol message by
      # message; {#run} adds only the frame reading.
      #
      # @param body [String] one JSON-RPC message
      def handle_frame(body)
        message = parse_message(body)
        return unless message

        method_name = message['method']
        id = message['id']
        unless method_name.is_a?(String)
          return respond_error(id, INVALID_REQUEST, 'Invalid Request') if message.key?('id')

          return
        end

        handler = METHODS[method_name]
        unless handler
          return respond_error(id, METHOD_NOT_FOUND, "Method not found: #{method_name}") if message.key?('id')

          return
        end

        if handler.response && message.key?('id')
          respond(id, handler, message['params'])
        else
          notify(handler, message['params'])
        end
      end

      # ---- Protocol handlers: public so the METHODS table calls them by name ----

      # `initialize`: advertise full-document text sync, formatting,
      # document symbols and the navigation capabilities (#764). The
      # client's params carry its own capabilities and are not needed
      # to answer.
      def handle_initialize(_params)
        Protocol::InitializeResult.new(
          capabilities: Protocol::ServerCapabilities.new(
            text_document_sync: Protocol::ServerCapabilities::FULL_SYNC,
            document_formatting_provider: true,
            document_symbol_provider: true,
            definition_provider: true,
            document_link_provider: true,
            references_provider: true,
            rename_provider: Protocol::RenameOptions.new(prepare_provider: true),
            code_action_provider: true
          ),
          server_info: Protocol::ServerInfo.new(name: SERVER_NAME,
                                                version: Ceradoc::VERSION)
        )
      end

      # `initialized`: the client's acknowledgement of the initialize
      # result; there is nothing to do.
      def handle_initialized(_params)
        nil
      end

      # `shutdown`: the client asks the server to stop answering
      # requests; the session ends on the following `exit`.
      def handle_shutdown(_params)
        @shutdown = true
        nil
      end

      # `exit`: end the loop. {#run} then answers with the exit status
      # the protocol asks for.
      def handle_exit(_params)
        @stop = true
        nil
      end

      # `textDocument/didOpen`: store the document and publish the
      # findings of its text.
      def handle_did_open(params)
        document = @store.open(params.text_document)
        publish_diagnostics(document)
        nil
      end

      # `textDocument/didChange` (full-document sync): replace the stored
      # text with the last content change and publish the findings of
      # the new text.
      def handle_did_change(params)
        document = @store.change(params.text_document, params.content_changes)
        publish_diagnostics(document) if document
        nil
      end

      # `textDocument/didSave`: lint the saved text again.
      def handle_did_save(params)
        document = @store.fetch(params.text_document.uri)
        publish_diagnostics(document) if document
        nil
      end

      # `textDocument/didClose`: drop the document and clear its
      # diagnostics on the client.
      def handle_did_close(params)
        uri = params.text_document.uri
        @store.close(uri)
        publish(uri, nil)
        nil
      end

      # `textDocument/formatting`: one whole-document TextEdit carrying
      # the canonical text — or an empty list when the document is
      # already canonical, or its format has no formatter.
      def handle_formatting(params)
        document = @store.fetch(params.text_document.uri)
        return [] if document.nil?

        format = Languages.format_for(document)
        return [] unless format && Ceradoc::Formatter.formats.include?(format)

        canonical = Ceradoc::Formatter.format(document.text, format: format)
        return [] if canonical == document.text

        [Protocol::TextEdit.new(range: Text.whole_range(document.text),
                                new_text: canonical)]
      end

      # `textDocument/documentSymbol`: the section outline of the
      # document parsed to its CoreModel.
      def handle_document_symbol(params)
        document = @store.fetch(params.text_document.uri)
        return [] if document.nil?

        format = Languages.format_for(document)
        return [] if format.nil?

        core = Ceradoc.parse(document.text, format: format)
        Symbols.build(core, text: document.text)
      end

      # `textDocument/definition`: the anchor an xref points at, an
      # anchor itself, or the document a local include/image/link opens
      # (#764). Location, or null when nothing resolves.
      def handle_definition(params)
        uri = params.text_document.uri
        return nil if @store.fetch(uri).nil?

        target = workspace.definition(uri, params.position)
        return nil if target.nil?

        location(target)
      end

      # `textDocument/documentLink`: the document's `include::`,
      # `image::` and local `link:` targets resolved to file URIs (#764).
      def handle_document_link(params)
        uri = params.text_document.uri
        return [] if @store.fetch(uri).nil?

        workspace.document_links(uri).map do |link|
          Protocol::DocumentLink.new(range: link.range, target: link.target_uri)
        end
      end

      # `textDocument/references`: every xref pointing at the anchor
      # under the cursor, across the workspace (#764).
      def handle_references(params)
        uri = params.text_document.uri
        return [] if @store.fetch(uri).nil?

        include_declaration =
          !params.context.nil? && params.context.include_declaration == true
        workspace.references_at(uri, params.position,
                                include_declaration: include_declaration)
                 .map { |target| location(target) }
      end

      # `textDocument/prepareRename`: the range the rename replaces and
      # the current anchor name, or null when not renameable (#764).
      def handle_prepare_rename(params)
        uri = params.text_document.uri
        return nil if @store.fetch(uri).nil?

        prepare = workspace.prepare_rename(uri, params.position)
        return nil if prepare.nil?

        Protocol::PrepareRenameResult.new(range: prepare.range,
                                          placeholder: prepare.placeholder)
      end

      # `textDocument/rename`: rename the anchor and update its xrefs
      # across the workspace as a WorkspaceEdit (#764).
      def handle_rename(params)
        uri = params.text_document.uri
        return nil if @store.fetch(uri).nil?

        edits = workspace.rename(uri, params.position, params.new_name)
        return nil if edits.nil?

        workspace_edit(edits)
      end

      # `textDocument/codeAction`: quick fixes for an unformatted
      # document (the formatter diff) and for lint rules that expose a
      # mechanical fix (#764).
      def handle_code_action(params)
        uri = params.text_document.uri
        document = @store.fetch(uri)
        return [] if document.nil?

        actions = []
        format_action = formatting_code_action(document)
        actions << format_action if format_action
        actions.concat(lint_code_actions(document, params))
        actions
      end

      private

      # Answer one request: parse the params into the method's model,
      # run the handler, and write the reply envelope. A params error is
      # -32602; anything else the handler raises is -32603.
      def respond(id, handler, raw_params)
        params = parse_params(handler.params, raw_params)
        result = public_send(handler.handler, params)
        write(handler.response.new(jsonrpc: JSONRPC_VERSION, id: id, result: result))
      rescue ProtocolError => e
        respond_error(id, e.code, e.message)
      rescue StandardError => e
        respond_error(id, INTERNAL_ERROR, error_message(e))
      end

      # Run one notification. A notification is one-way — there is no
      # reply envelope to carry a failure — so a handler fault is logged
      # and the loop keeps serving.
      def notify(handler, raw_params)
        params = parse_params(handler.params, raw_params)
        public_send(handler.handler, params)
      rescue StandardError => e
        Ceradoc::Logger.warn("lsp #{handler.handler}: #{error_message(e)}")
      end

      # The parsed JSON object of a frame. A frame that is not JSON
      # answers -32700, one that is not a JSON object -32600; both leave
      # the loop serving.
      def parse_message(body)
        message = JSON.parse(body)
        return message if message.is_a?(Hash)

        respond_error(nil, INVALID_REQUEST, 'Invalid Request')
        nil
      rescue JSON::ParserError => e
        respond_error(nil, PARSE_ERROR, "Parse error: #{e.message}")
        nil
      end

      # The params object parsed into the method's model; a wrong shape
      # is the JSON-RPC Invalid params error. The model loads through its
      # JSON mapping — the wire shape the params object arrives in — so
      # the object is rendered back to JSON for the generated loader.
      def parse_params(model_class, raw)
        return nil if model_class.nil?

        raw = {} if raw.nil?
        raise InvalidParams, 'params must be an object' unless raw.is_a?(Hash)

        model_class.from_json(JSON.generate(raw))
      end

      # The findings of the document's current text: the registered rule
      # set of the document's format, run over the in-memory text and
      # anchored at the document URI. Text that does not parse — an
      # editor buffer mid-edit — publishes no findings rather than a
      # failed notification.
      def lint(document)
        format = Languages.format_for(document)
        return [] if format.nil?

        Ceradoc::Lint.run_text(document.text, format: format, anchor: document.uri)
      rescue StandardError
        []
      end

      # The navigation index over the open documents and their includes.
      def workspace
        Workspace.new(@store.documents)
      end

      def location(target)
        Protocol::Location.new(uri: target.uri, range: target.range)
      end

      # A WorkspaceEdit over typed `documentChanges`: one TextDocumentEdit
      # per document, carrying the open document version when there is one.
      def workspace_edit(edits)
        changes = edits.map do |uri, list|
          document = @store.fetch(uri)
          Protocol::TextDocumentEdit.new(
            text_document: Protocol::OptionalVersionedTextDocumentIdentifier.new(
              uri: uri, version: document&.version
            ),
            edits: list.map do |edit|
              Protocol::TextEdit.new(range: edit.range, new_text: edit.new_text)
            end
          )
        end
        Protocol::WorkspaceEdit.new(document_changes: changes)
      end

      # The formatter quick fix for a document that is not canonical.
      def formatting_code_action(document)
        format = Languages.format_for(document)
        return nil unless format && Ceradoc::Formatter.formats.include?(format)

        canonical = Ceradoc::Formatter.format(document.text, format: format)
        return nil if canonical == document.text

        edit = Workspace::Edit.new(range: Text.whole_range(document.text),
                                   new_text: canonical)
        Protocol::CodeAction.new(
          title: 'Format document (ceradoc)',
          kind: 'quickfix',
          edit: workspace_edit(document.uri => [edit])
        )
      end

      # Quick fixes from the lint rules for the diagnostics the client
      # named in the codeAction context.
      def lint_code_actions(document, params)
        format = Languages.format_for(document)
        return [] if format.nil?

        requested = params.context ? params.context.diagnostics : []
        return [] if requested.nil? || requested.empty?

        codes = requested.map(&:code).compact
        Ceradoc::Lint.fixes(document.text, format: format, anchor: document.uri)
                     .select { |fix| codes.include?(fix.code) }
                     .map do |fix|
          matching = requested.select { |diagnostic| diagnostic.code == fix.code }
          edit = Workspace::Edit.new(range: fix_range(fix),
                                     new_text: fix.replacement.to_s)
          Protocol::CodeAction.new(
            title: fix.title || "Fix #{fix.code}",
            kind: 'quickfix',
            diagnostics: matching,
            edit: workspace_edit(document.uri => [edit])
          )
        end
      end

      def fix_range(fix)
        line = [fix.line.to_i, 1].max - 1
        column = fix.column.to_i
        start = Text.position(line, column)
        finish = Text.position(line, column + fix.length.to_i)
        Text.range(start, finish)
      end

      # Publish the lint channel's FileDiagnostics entry for one
      # document; an empty diagnostics list when there is none.
      def publish_diagnostics(document)
        publish(document.uri, @channel.entries(lint(document)).first)
      end

      def publish(uri, entry)
        params = entry || Ceradoc::Lint::Channel::Lsp::FileDiagnostics.new(
          uri: uri, diagnostics: []
        )
        write(Protocol::PublishDiagnosticsNotification.new(
                jsonrpc: JSONRPC_VERSION,
                method: Protocol::PublishDiagnosticsNotification::METHOD,
                params: params
              ))
      end

      def respond_error(id, code, message)
        write(Protocol::ErrorResponse.new(
                jsonrpc: JSONRPC_VERSION,
                id: id,
                error: Protocol::ErrorObject.new(code: code, message: message)
              ))
      end

      def write(model)
        @framing.write(model.to_json)
      end

      def error_message(error)
        "#{error.class.name.split('::').last}: #{error.message}"
      end
    end
  end
end
