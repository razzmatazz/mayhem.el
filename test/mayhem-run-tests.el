;;; mayhem-run-tests.el --- Tests for mayhem-run.el  -*- lexical-binding: t; -*-

;;; Commentary:

;; Tests for a run's page refetching itself.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'mayhem-run)

(vui-defcomponent mayhem-run-tests--reader ()
  "Reads run 7, as a run's page does."
  :render (vui-text (format "%S" (plist-get (mayhem-run--use-run "o" "p" "t" 7) :data))))

(ert-deftest mayhem-run-test-refetches-only-while-shown ()
  "A going run is refetched while a window shows its page, and once shown again."
  (let* ((mayhem-sync--db (mayhem-sync--create (sqlite-open nil)))
         (mayhem-sync--loading (make-hash-table :test #'equal))
         (mayhem-sync--resources (make-hash-table :test #'eq))
         (mayhem-sync--subscriptions (make-hash-table :test #'equal))
         (mayhem-run-refresh-interval 0.02)
         (mayhem-sync-fresh-for 0)
         (vui-render-delay nil)
         (ended nil)
         (fetches 0)
         (buf (get-buffer-create "*mayhem-run-test*"))
         (other (get-buffer-create "*mayhem-run-test-other*")))
    (mayhem-sync-define-resource run (_owner _project _target _number)
      :fetch (lambda (done)
               (cl-incf fetches)
               ;; Later, as the API does.
               (run-at-time 0 nil done t `((run (started . "s") (ended . ,ended))))))
    (cl-flet ((fetches-in (seconds)
                (let ((before fetches))
                  (with-timeout (seconds)
                    (while t (accept-process-output nil 0.01)))
                  (- fetches before))))
      (unwind-protect
          (save-window-excursion
            (with-current-buffer buf (mayhem-page-mode))
            (vui-mount (vui-component 'mayhem-run-tests--reader) (buffer-name buf))
            (should (> (fetches-in 0.2) 1))
            (switch-to-buffer other)
            (should (= (fetches-in 0.2) 0))
            ;; Shown again, it need not wait for its next tick.
            (let ((before fetches))
              (switch-to-buffer buf)
              (mayhem-sync--catch-up buf)
              (should (= fetches (1+ before))))
            (should (> (fetches-in 0.2) 1))
            ;; Ended, it is left alone.
            (setq ended "e")
            (fetches-in 0.1)
            (should (= (fetches-in 0.2) 0)))
        (kill-buffer buf)
        (kill-buffer other)))))

(provide 'mayhem-run-tests)
;;; mayhem-run-tests.el ends here
