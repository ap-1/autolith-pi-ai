(in-package #:autolith-pi-ai)

(defstruct gateway process pid url token)

(defvar *gateway* nil)
(defvar *gateway-lock* (bordeaux-threads:make-lock "autolith-pi-ai gateway"))

(defun start-gateway ()
  (let ((process nil))
    (handler-case
        (sb-sys:with-deadline (:seconds 30)
          (setf process (uiop:launch-program '("autolith-pi-ai" "serve")
                                             :input :stream :output :stream))
          (let ((ready (argo:json-decode (read-line (uiop:process-info-output process)))))
            (make-gateway :process process
                          :pid (sb-posix:getpid)
                          :url (argo:json-get ready "url")
                          :token (argo:json-get ready "token"))))
      ((or error sb-sys:deadline-timeout) (condition)
        (when process
          (uiop:terminate-process process :urgent t)
          (uiop:close-streams process))
        (error 'autolith::authentication-error
               :message (format nil "Could not start autolith-pi-ai: ~A" condition))))))

(defun stop-gateway ()
  (bordeaux-threads:with-lock-held (*gateway-lock*)
    (when *gateway*
      (uiop:close-streams (gateway-process *gateway*))
      (setf *gateway* nil))))

(defun ensure-gateway ()
  (bordeaux-threads:with-lock-held (*gateway-lock*)
    ;; A saved image restores *GATEWAY* without its process.
    (if (and *gateway*
             (= (gateway-pid *gateway*) (sb-posix:getpid))
             (uiop:process-alive-p (gateway-process *gateway*)))
        *gateway*
        (setf *gateway* (start-gateway)))))
