(in-package #:autolith-pi-ai)

(defparameter *provider-name* "pi-anthropic")
(defparameter *login-hint* "run autolith-pi-ai login in a terminal")

(defclass gateway-credential-manager (autolith::credential-manager) ())

(defmethod cl-rfc8628:credential-manager-provider-label ((manager gateway-credential-manager))
  "Anthropic OAuth subscription")

(defmethod cl-rfc8628:credential-manager-login-hint ((manager gateway-credential-manager))
  *login-hint*)

(defmethod cl-rfc8628:credential-manager-refreshable-p ((manager gateway-credential-manager))
  nil)

(defun auth-database ()
  (merge-pathnames "pi-anthropic-auth.db"
                   (autolith::platform-application-root autolith::*platform* ':state)))

(defmethod autolith::credential-manager-local-status ((manager gateway-credential-manager))
  (if (probe-file (auth-database)) ':available ':missing))

(defmethod cl-rfc8628:credential-manager-load ((manager gateway-credential-manager))
  (let ((token (gateway-token (ensure-gateway))))
    (make-instance 'cl-rfc8628:oauth-credentials
                   :access-token token
                   :refresh-token nil
                   ;; Required, but unused here. Autolith redacts it from responses, so reuse
                   ;; the token, which is redacted anyway.
                   :account-id token
                   :expires-at nil
                   :source-path (auth-database))))

(defmethod autolith::call-with-credentials
    ((manager gateway-credential-manager) function &key force-refresh)
  (declare (ignore force-refresh))
  (funcall function (cl-rfc8628:credential-manager-load manager)))

(defclass pi-anthropic-provider
    (autolith::anthropic-product-provider-mixin
     autolith::session-preserving-provider-mixin
     cl-llm-provider-api:subscription-provider
     cl-llm-provider-api:anthropic-messages-provider)
  ())

(defmethod autolith::provider-account-label ((provider pi-anthropic-provider))
  "Anthropic OAuth subscription")

(defmethod cl-llm-provider-api:provider-family ((provider pi-anthropic-provider))
  ':anthropic)

(defmethod autolith::provider-prompt-cache-lifetime ((provider pi-anthropic-provider))
  (autolith::provider-prompt-cache-ttl-seconds
   (cl-llm-provider-api:provider-configuration provider)))

(defmethod autolith::provider-prompt-cache-retention-estimate ((provider pi-anthropic-provider))
  (autolith::provider-prompt-cache-lifetime provider))

(defmethod autolith::provider-authenticate
    ((provider pi-anthropic-provider) &key stream open-browser-p)
  (declare (ignore stream open-browser-p))
  (error 'autolith::authentication-error
         :message (format nil "To sign in, ~A." *login-hint*)))

(defun supported-effort (configuration)
  "Return the configured effort if pi-ai lists it for the configured model."
  (let ((effort (autolith::configuration-wire-effort configuration)))
    (find effort
          (autolith::provider-model-reasoning-efforts-for
           (autolith::config :model configuration)
           :provider *provider-name*)
          :test #'equal)))

(defun forced-tool-p (request)
  "Return true if REQUEST forces a named tool, which Claude rejects with thinking."
  (let ((choice (argo:json-get request "tool_choice")))
    (and (hash-table-p choice)
         (equal (argo:json-get choice "type") "tool"))))

(defmethod cl-llm-provider-api:provider-request-object :around
    ((provider pi-anthropic-provider) (conversation autolith::conversation) (tool-namespaces vector)
     &key &allow-other-keys)
  "Add the configured effort, from which pi-ai chooses the model's thinking mode."
  (multiple-value-bind (request delivery) (call-next-method)
    (let ((effort (supported-effort
                   (cl-llm-provider-api:provider-configuration provider))))
      (when (and effort (not (forced-tool-p request)))
        (let ((output (or (argo:json-get request "output_config")
                          (argo:json-object))))
          (setf (gethash "effort" output) effort
                (gethash "output_config" request) output))))
    (values request delivery)))

(defmethod autolith::provider-open-response-stream
    ((provider pi-anthropic-provider) (request hash-table) &key credentials conversation)
  (declare (ignore credentials conversation))
  (let ((gateway (ensure-gateway)))
    (handler-case
        (autolith::provider-post-event-stream
         (concatenate 'string (gateway-url gateway) "/v1/messages")
         (autolith::json-encode-utf8 request)
         :headers `(("Authorization" . ,(concatenate 'string "Bearer " (gateway-token gateway)))
                    ("Content-Type" . "application/json")
                    ("Accept" . "text/event-stream")))
      (autolith::http-request-failed (condition)
        (autolith::provider-signal-transport-failure provider condition)))))

(defun thinking-text (line)
  "Return the thinking text in the SSE LINE, or NIL if it has none."
  (let ((data (and (stringp line)
                   (search "thinking_delta" line)
                   (cl-llm-provider-api:sse-data-line line))))
    (when data
      (let* ((event (ignore-errors (argo:json-decode data)))
             (delta (and (hash-table-p event) (argo:json-get event "delta")))
             (text (and (hash-table-p delta)
                        (equal (argo:json-get delta "type") "thinking_delta")
                        (argo:json-get delta "thinking"))))
        (when (and (stringp text) (plusp (length text)))
          (autolith::provider--sanitize-wire-value text))))))

(defmethod cl-llm-provider-api:provider-consume-stream :around
    ((provider pi-anthropic-provider) stream event-callback &key headers)
  "Report thinking text, for which the Anthropic client only reports progress."
  (if (and event-callback
           (autolith::config :reasoning-traces-p
                             (cl-llm-provider-api:provider-configuration provider)))
      (let* ((read-line-function cl-llm-provider-api:*sse-read-line-function*)
             (thinking nil)
             (cl-llm-provider-api:*sse-read-line-function*
               (lambda (stream)
                 (let ((line (funcall read-line-function stream)))
                   (setf thinking (or (thinking-text line) thinking))
                   line))))
        (call-next-method
         provider stream
         (lambda (event)
           ;; Errors from the callback would look like read failures if it ran in the reader.
           (let ((text (shiftf thinking nil)))
             (funcall event-callback
                      (if (and text (typep event 'cl-llm-provider-api:generation-progress-event))
                          (make-instance 'cl-llm-provider-api:reasoning-delta-event :text text)
                          event))))
         :headers headers))
      (call-next-method)))

(defun make-provider (configuration &key reasoning-summaries-p)
  (declare (ignore reasoning-summaries-p))
  (make-instance 'pi-anthropic-provider
                 :configuration configuration
                 :credential-manager (make-instance 'gateway-credential-manager)
                 :session-id (autolith::make-identifier)))

(defun available-models ()
  (loop for model across (argo:json-decode
                          (uiop:run-program '("autolith-pi-ai" "models") :output :string))
        collect (list :name (argo:json-get model "name")
                      :context-window (argo:json-get model "contextWindow")
                      :reasoning-efforts (coerce (argo:json-get model "efforts") 'list))))

(defun activate (context)
  (declare (ignore context))
  (let ((source (autolith::current-registration-source)))
    (autolith:register-provider *provider-name*
                                 :description "Anthropic OAuth subscription through pi-ai"
                                 :family ':anthropic
                                 :protocol ':messages
                                 :models (available-models)
                                 :factory #'make-provider
                                 ;; Required, but the real port is chosen at startup.
                                 :endpoint "http://127.0.0.1/v1/messages"
                                 :source source)
    (lambda ()
      (autolith:unregister-provider *provider-name* :source source)
      (stop-gateway))))
