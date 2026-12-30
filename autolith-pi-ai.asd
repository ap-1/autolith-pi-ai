(asdf:defsystem "autolith-pi-ai"
  :description "Anthropic OAuth subscription provider for Autolith."
  :version "0.1.0"
  :defsystem-depends-on ("autolith-asdf")
  :class "autolith-asdf:system"
  :activate "autolith-pi-ai:activate"
  :depends-on ("autolith" "argo" "bordeaux-threads" "cl-llm-provider-api" "uiop")
  :pathname "src"
  :serial t
  :components ((:file "package")
               (:file "gateway")
               (:file "provider")))
