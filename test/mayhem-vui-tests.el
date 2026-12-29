;;; mayhem-vui-tests.el --- Tests for mayhem-vui.el  -*- lexical-binding: t; -*-

;;; Commentary:

;; Tests for what a page part shows for a sync snapshot.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'mayhem-vui)

(ert-deftest mayhem-vui-test-snapshot-view-skeleton-until-data ()
  (should (eq (mayhem-snapshot-view '(:loading t) "x" 'skeleton #'ignore) 'skeleton))
  (should (eq (mayhem-snapshot-view nil "x" 'skeleton #'ignore) 'skeleton))
  ;; A retry of a failed first fetch shows the skeleton again.
  (should (eq (mayhem-snapshot-view '(:error "e" :loading t) "x" 'skeleton #'ignore)
              'skeleton)))

(ert-deftest mayhem-vui-test-snapshot-view-error-without-data ()
  (should-not (memq (mayhem-snapshot-view '(:error "HTTP 500: e") "x" 'skeleton #'ignore)
                    '(skeleton nil))))

(ert-deftest mayhem-vui-test-snapshot-view-renders-data ()
  (should (equal (mayhem-snapshot-view '(:fetched-at 1.0 :data (1) :error "e")
                                       "x" 'skeleton #'identity)
                 '(1))))

(ert-deftest mayhem-vui-test-skeleton-bar ()
  (let ((bar (mayhem-skeleton-bar 3)))
    (should (equal bar "   "))
    (should (eq (get-text-property 0 'face bar) 'mayhem-skeleton))))

(defun mayhem-vui-tests--parts (vnode)
  "Return VNODE's text as a list: a link's as (LINK TEXT), else a string."
  (cond ((vui-vnode-fragment-p vnode)
         (mapcan #'mayhem-vui-tests--parts (vui-vnode-fragment-children vnode)))
        ((vui-vnode-button-p vnode) (list (list 'link (vui-vnode-button-label vnode))))
        ((vui-vnode-text-p vnode) (list (vui-vnode-text-content vnode)))))

(ert-deftest mayhem-vui-test-page-heading-links-enclosing-pages ()
  (cl-letf (((symbol-function 'mayhem--host) (lambda () "h.example")))
    (should (equal (mayhem-vui-tests--parts (mayhem-page-heading "dashboard" nil nil nil))
                   '("h.example" "  dashboard" "\n")))
    (should (equal (mayhem-vui-tests--parts (mayhem-page-heading "target" "o" "p" "t"))
                   '("h.example" "/" (link "o") "/" (link "p") "/" "t" "  target" "\n")))
    (should (equal (mayhem-vui-tests--parts (mayhem-page-heading "test case" "o" "p" "t" "#3"))
                   '("h.example" "/" (link "o") "/" (link "p") "/" (link "t") "/" "#3"
                     "  test case" "\n")))
    (should (equal (mayhem-vui-tests--parts (mayhem-target-page-heading "run #3" "o" "p" "t"))
                   '("h.example" "/" (link "o") "/" (link "p") "/" (link "t")
                     "  target," " run #3" "\n")))
    (should (equal (mayhem-vui-tests--parts
                    (mayhem-target-page-heading
                     (list (mayhem-run-link "o" "p" "t" 3) ", tests") "o" "p" "t"))
                   '("h.example" "/" (link "o") "/" (link "p") "/" (link "t")
                     "  target," " " (link "run #3") ", tests" "\n")))
    (should (equal (mayhem-vui-tests--parts
                    (mayhem-page-heading "target" "o" "p" "stretch-20171101-6-75k-unknown-adv-3"))
                   '("h.example" "/" (link "o") "/" (link "p") "/"
                     "stretch-2017…known-adv-3" "  target" "\n")))))

(ert-deftest mayhem-vui-test-columns-fit-widest ()
  (should (equal (mayhem-columns '(("#2" "completed" "" "1 defect")
                                   ("#10" "failed" "" "0 defects"))
                                 '(3))
                 '("#2   completed   1 defect"
                   "#10  failed     0 defects"))))

(ert-deftest mayhem-vui-test-columns-header ()
  (should (equal (mapcar #'substring-no-properties
                         (mayhem-columns '(("#2" "" "1") ("#10" "" "12"))
                                         '(2) '("Run" "Cov" "Def")))
                 '("RUN  DEF"
                   "#2     1"
                   "#10   12"))))

(ert-deftest mayhem-vui-test-columns-header-span ()
  (should (equal (mapcar #'substring-no-properties
                         (mayhem-columns '(("#2" "1" "1 high") ("#10" "12" ""))
                                         '(1) '("Run" "Defects" nil)))
                 '("RUN  DEFECTS"
                   "#2    1  1 high"
                   "#10  12"))))

(ert-deftest mayhem-vui-test-defect-ids-pad-alike ()
  (should (equal (mayhem-defect-ids '(((defect_number . 7)) ((defect_number . 1234))))
                 '("!7   " "!1234")))
  (should (equal (mayhem-defect-ids nil) nil)))

(defun mayhem-vui-tests--line (max-width parts)
  "Return the text of the `mayhem-line' of PARTS, on a page MAX-WIDTH wide."
  (let ((mayhem-max-width max-width))
    (with-temp-buffer
      (vui-render (mayhem-line parts))
      (buffer-substring-no-properties (point-min) (point-max)))))

(ert-deftest mayhem-vui-test-line-fits-page ()
  ;; Padded to the column's width when the page has room...
  (should (equal (mayhem-vui-tests--line 40 (list "ab " (mayhem-fit "t" 4) " #1"))
                 "ab t    #1\n"))
  ;; ...and cut when it has not.
  (should (equal (mayhem-vui-tests--line 20 (list "ab " (mayhem-fit "title long name" 30) " #1"))
                 "ab title long na… #1\n")))

(ert-deftest mayhem-vui-test-cut-middle ()
  (should (equal (mayhem-cut-middle "short" 10) "short"))
  (should (equal (mayhem-cut-middle "stretch-20171101-adv-3" 11) "stret…adv-3"))
  (should (= (string-width (mayhem-cut-middle "stretch-20171101-adv-3" 11)) 11)))

(ert-deftest mayhem-vui-test-rows-highlight-apart ()
  ;; Hovering one row must not light up its neighbours too.
  (with-temp-buffer
    (vui-render (vui-fragment (mayhem-row "one\n" #'ignore "RET: x")
                              (mayhem-row (list "two") #'ignore "RET: x")))
    (should (eq (get-text-property 1 'mouse-face) 'highlight))
    (should-not (get-text-property 4 'mouse-face))
    (should (eq (get-text-property 5 'mouse-face) 'highlight))
    (should-not (get-text-property 8 'mouse-face))))

(defun mayhem-vui-tests--text (vnode)
  "Return the text VNODE renders, without its properties."
  (with-temp-buffer
    (vui-render vnode)
    (buffer-substring-no-properties (point-min) (point-max))))

(ert-deftest mayhem-vui-test-unfold-list-animates ()
  "The button unfolds every row, then folds them back, leaving no timer."
  (let ((buffer "*mayhem-vui-test*")
        (timers (length timer-list)))
    (cl-flet ((press (label rows)
                (goto-char (point-min))
                (search-forward label)
                (push-button (match-beginning 0))
                (let ((tries 0))
                  (while (and (< (cl-incf tries) 100)
                              (not (and (= (how-many "^row" (point-min) (point-max)) rows)
                                        (= (length timer-list) timers))))
                    (accept-process-output nil 0.02)))
                (should (= (how-many "^row" (point-min) (point-max)) rows))
                (should (= (length timer-list) timers))))
      (unwind-protect
          (save-window-excursion
            (vui-mount (vui-component 'mayhem-unfold-list
                         :rows (mapcar (lambda (n) (vui-text (format "row %d\n" n)))
                                       (number-sequence 1 20))
                         :limit 3 :what "rows")
                       buffer)
            (with-current-buffer buffer
              (press "Show all 20 rows" 20)
              (press "Show fewer" 3)))
        (kill-buffer buffer)))))

(vui-defcomponent mayhem-vui-tests--reader ()
  "Shows the resource (thing)."
  :render (vui-text (format "n=%s" (plist-get (mayhem-sync-use-resource '(thing)) :data))))

(ert-deftest mayhem-vui-test-hidden-page-renders-when-shown ()
  "A page no window shows renders what changed once shown, not before."
  (let* ((mayhem-sync--db (mayhem-sync--create (sqlite-open nil)))
         (mayhem-sync--loading (make-hash-table :test #'equal))
         (mayhem-sync--resources (make-hash-table :test #'eq))
         (mayhem-sync--subscriptions (make-hash-table :test #'equal))
         (vui-render-delay nil)
         (done nil)
         (renders 0)
         (count (lambda (&rest _) (cl-incf renders)))
         (buf (get-buffer-create "*mayhem-vui-test*"))
         (other (get-buffer-create "*mayhem-vui-test-other*")))
    (mayhem-sync-define-resource thing ()
      :fetch (lambda (d) (setq done d)))
    (cl-flet ((change (n)
                (mayhem-sync-request '(thing) t)
                (funcall done t n))
              (text () (with-current-buffer buf (buffer-string)))
              (stale () (buffer-local-value 'mayhem-sync--stale buf)))
      (unwind-protect
          (save-window-excursion
            (with-current-buffer buf (mayhem-page-mode))
            (vui-mount (vui-component 'mayhem-vui-tests--reader) (buffer-name buf))
            (advice-add 'vui-rerender :before count)
            (funcall done t 1)
            (should (string-search "n=1" (text)))
            (should (= renders 1))
            (switch-to-buffer other)
            (change 2)
            (change 3)
            (should (string-search "n=1" (text)))
            (should (= renders 1))
            (should (stale))
            ;; Batch Emacs does not redisplay, so run what the hook would.
            (should (memq #'mayhem-sync--on-shown
                          (buffer-local-value 'window-buffer-change-functions buf)))
            (switch-to-buffer buf)
            (mayhem-sync--on-shown (selected-window))
            (accept-process-output nil 0.05)
            (should (string-search "n=3" (text)))
            (should (= renders 2))
            (should-not (stale))
            ;; Killed before its render, it is left alone.
            (switch-to-buffer other)
            (change 4)
            (should (stale))
            (kill-buffer buf)
            (mayhem-sync--render-stale buf)
            (should (= renders 2)))
        (advice-remove 'vui-rerender count)
        (when (buffer-live-p buf) (kill-buffer buf))
        (kill-buffer other)))))

(ert-deftest mayhem-vui-test-block-long ()
  (let ((text (mapconcat (lambda (n) (format "line %d" n)) (number-sequence 1 20) "\n")))
    ;; A long block shows its first lines, and a button the rest...
    (should (equal (mayhem-vui-tests--text (mayhem-block "Out" text t))
                   (concat "\nOut\n"
                           (mapconcat (lambda (n) (format "line %d\n" n))
                                      (number-sequence 1 mayhem-block-lines) "")
                           "[Show all 20 lines]\n")))
    ;; ...but not unless asked to.
    (should (equal (mayhem-vui-tests--text (mayhem-block "Out" text))
                   (concat "\nOut\n" text "\n"))))
  ;; A short one shows whole, with no button.
  (should (equal (mayhem-vui-tests--text (mayhem-block "Out" "a\nb\n" t)) "\nOut\na\nb\n")))

(ert-deftest mayhem-vui-test-copy-url ()
  (cl-letf (((symbol-function 'mayhem--read-config) (lambda () '((url . "https://h/")))))
    (with-temp-buffer
      (let (kill-ring)
        (setq mayhem-page '(run "o" "p" "t" 7))
        (mayhem-copy-url)
        (mayhem-copy-url t)
        (setq mayhem-page '(defect "o" "p" "t" 12 nil))
        (mayhem-copy-url t)
        (should (equal kill-ring '("https://h/o/p/t/-/defects/12" "o/p/t/7"
                                   "https://h/o/p/t/7"))))
      (setq mayhem-page nil)
      (should-error (mayhem-copy-url) :type 'user-error))))

(ert-deftest mayhem-vui-test-copy-url-at-point ()
  ;; A row or link's page or URL, else the buffer's page.
  (cl-letf (((symbol-function 'mayhem--read-config) (lambda () '((url . "https://h/")))))
    (with-temp-buffer
      (vui-render (vui-fragment (mayhem-row "run\n" '(run "o" "p" "t" 7) "RET: x")
                                (mayhem-link "ci" "https://ci.example/1")
                                (vui-text "\nplain")))
      (setq mayhem-page '(target "o" "p" "t"))
      (let (kill-ring)
        (dolist (pos '(1 5 9))
          (goto-char pos)
          (mayhem-copy-url))
        (goto-char 1)
        (mayhem-copy-url t)
        (should (equal kill-ring '("o/p/t/7" "https://h/o/p/t" "https://ci.example/1"
                                   "https://h/o/p/t/7")))))))

(ert-deftest mayhem-vui-test-heading-text ()
  ;; A heading's text, links and all, with its faces.
  (cl-letf (((symbol-function 'mayhem--host) (lambda () "h")))
    (let ((text (mayhem--vnode-text
                 (mayhem-target-page-heading
                  (list (mayhem-run-link "o" "p" "t" 3 nil 'bold) ", tests") "o" "p" "t"))))
      (should (equal text "h/o/p/t  target, run #3, tests\n"))
      (should (eq (get-text-property 0 'face text) 'mayhem-section-heading))
      (should (eq (get-text-property (string-search "run" text) 'face text) 'bold)))))

(ert-deftest mayhem-vui-test-pin-line ()
  ;; The pinned line follows the notice, is plain text, and a click on
  ;; it goes to the top.
  (let ((line (mayhem--pin-line
               (concat (propertize "h/o" 'mouse-face 'highlight 'keymap 'x) "  target\n")
               "Offline" 80)))
    (should (string-prefix-p "Offline  h/o  target " line))
    (should-not (get-text-property 9 'mouse-face line))
    (should-not (get-text-property 9 'keymap line))
    (should (eq (lookup-key (get-text-property 9 'local-map line) [header-line mouse-1])
                #'mayhem-sticky-top))
    (should (equal (get-text-property (1- (length line)) 'display line)
                   '(space :align-to 80))))
  (should (string-prefix-p "h/o " (mayhem--pin-line "h/o" "" 80))))

(ert-deftest mayhem-vui-test-pin-line-status ()
  ;; The status leads, after the notice; the heading gives way to the
  ;; page's width first.
  (let ((pin (lambda (width &optional notice)
               (substring-no-properties
                (mayhem--pin-line "h/o/p/t  target, run #3\n" notice width "failed")))))
    (should (equal (funcall pin 80) "failed  h/o/p/t  target, run #3 "))
    (should (equal (funcall pin 80 "Offline") "Offline  failed  h/o/p/t  target, run #3 "))
    (should (equal (funcall pin 20) "failed  h/o/p/t  ta… "))
    (should (equal (funcall pin 5) "fail… "))
    (should (equal (substring-no-properties (mayhem--pin-line "h/o" nil 80 ""))
                   "h/o "))))

(ert-deftest mayhem-vui-test-page-pins ()
  ;; A page is a sticky region pinning its heading, led by its status,
  ;; unless `mayhem-sticky-title' is nil.
  (with-temp-buffer
    (let ((heading (vui-text "Title\n")))
      (should (string-prefix-p "Title " (vui-vnode-region-sticky (mayhem-sticky-page heading))))
      (let ((page (mayhem-sticky-page heading :status "open" (vui-text "body"))))
        (should (string-prefix-p "open  Title " (vui-vnode-region-sticky page)))
        (should (= (length (vui-vnode-region-children page)) 2)))
      ;; It keeps to the page's width, not the window's.
      (cl-letf (((symbol-function 'mayhem-page-width) (lambda () 3)))
        (should (equal (get-text-property 3 'display
                                          (vui-vnode-region-sticky (mayhem-sticky-page heading)))
                       '(space :align-to 3))))
      (let ((mayhem-sticky-title nil))
        (should-not (vui-vnode-region-sticky (mayhem-sticky-page heading)))))))

(provide 'mayhem-vui-tests)
;;; mayhem-vui-tests.el ends here
