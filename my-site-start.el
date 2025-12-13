;; my-site-start.el --- -*- lexical-binding: t -*-
;;; Summary: set up personal .emacs.d/site-start.d/
;;
;; Copyright (C) era eriksson <http://www.iki.fi/~era/> 2008-2015
;; License: GPL v2
;; Version: see `my-site-start-version' below
;;
;;; Commentary:
;;
;; The purpose of my-site-start is to simplify maintenance of user libraries.
;; Instead of indefinitely tweaking your .emacs, just create a site-start.d
;; directory and add symlinks to the libraries you want to load into Emacs.
;;
;; See README.md for a more detailed introduction, and the customization
;; variables below for the rest.
;;
;; 2025-07-02 - Timothy Aldrich
;; Expanding on the original `my-site-start' to include the ability to tangle
;; then load org files if found in the site-start directory.  Also, ingest any
;; org files in the library directory.
;;
;; Usage: in your init.el
;; ;; load files here into library of babel
;; (my-site-start-library "~/.emacs.d/site-lib.d")
;; ;; load files here into Emacs (org files will be tangled first)
;; (my-site-start "~/.emacs.d/site-start.d")
;;
;; Github repository / download: <http://github.com/tripleee/my-site-start/>
;;
;;; History:
;;
;; 2025-05-06 Version 0.004 -- TRA: Organized variables and functions.
;;  - Converted `defvar' to `defcustom' where appropriate
;;  - Added ability to customize message output
;;  - Updated obsolete hook
;; 2015-02-25 Version 0.003 -- moved to Github; update documentation and links
;; 2009-02-09 Version 0.002 -- various tweaks and updated documentation
;; 2009-02-05 Version 0.001 -- first public beta.
;;
;; See changelog and version control history for details.
;;
;;; Code:

;;(require 'subr)   ; Not necessary, and doesn't (provide 'subr)
(require 'org)

;;; Constants

(defconst my-site-start-version "0.2.0"
  "Version number for `my-site-start' library.")

;;; Options

(defgroup my-site-start nil
  "Utility to manage loading of Emacs libraries at startup."
  :tag "my-site-start"
  :group 'initialization)

;;;; Enable

(defcustom my-site-start-inhibit-p nil
  "Set to non-nil to inhibit the running of `my-site-start' when loading."
  :type 'boolean
  :group 'my-site-start)

;;;; File selection

(defcustom my-site-start-file-name-regex
  (concat
   "\\(\\`\\|/\\)"
   "[0-9][0-9]"
   "[-A-Za-z0-9_+.#$%@]+"
   "\\.\\(org\\|el[n\\|c]?\\)$"
   )
  "*Regular expression to select which files to `load' from `my-site-start'.

If you change this setting, you might also need to change other settings.
The assumption that all selected files will have one or more numbers at the
beginning of the file name is present in several other parts of `my-site-start'
and so you will need to change at least `my-site-start-load-order-function'
if this is not true."
  :type 'string
  :group 'my-site-start)

(defcustom my-site-start-avoid-dir-regex
  (mapconcat #'regexp-quote '(".git"))
  "Regular expression of directory names to avoid.

These directories will be avoided in `my-site-start'when recursing into a
directory tree.

The regular expression is applied in a context where the match is
anchored to the beginning and end of the bare directory name, without
a full path."
  :type '(list string)
  :group 'my-site-start)

;;;; Sorting

(defcustom my-site-start-load-order-function #'my-site-start-sort-load-order
  "Function accepting a list of file names to be loaded.
Function must also return the list in sorted order.  Used in `my-site-start' to
decide the order in which to load files."
  :type 'function
  :group 'my-site-start)

;;;; Deferral

(defcustom my-site-start-defer-file-p-function #'my-site-start-defer-file-p
  "Function to determine whether loading of a file name should be deferred.

See `my-site-start-do-deferred-loads'."
  :type 'function
  :group 'my-site-start)

;;;; Logging

(defcustom my-site-start-logging-p t
  "If non-nil, log load actions to the `*Messages*' buffer."
  :type 'boolean
  :group 'my-site-start)

;;;; Hooks

(defcustom my-site-start-interactive-setup-hook
  (list (function my-site-start-do-deferred-loads))
  "Hook run at the end of loading user's startup files, if running on a terminal.

This provides a facility for deferring loading of features which are only
useful in interactive use, but not e.g. when batch-compiling Elisp files.

By default, the hook runs `my-site-start-do-deferred-loads'.

Technically, this hook is run from `term-setup-hook' in turn."
  :type 'hook
  :group 'my-site-start)

;;; Internal variables

(defvar my-site-start--deferred-load-files nil
  "List of files to load from `my-site-start-do-deferred-loads'.

This list is initially empty but gets filled by `my-site-start-split-deferred'.")


;;; Ingest files into library of babel

(defun my-site-start-library (dir &optional no-recursion)
  "Ingest files found in DIR that match `my-site-start-file-name-regex'.

The optional second argument NO-RECURSION says to not traverse any directories.

This function does not defer, since they must be loaded prior to calling
`my-site-start'."
  (mapc #'my-site-start-ingest
        (funcall my-site-start-load-order-function
         (my-site-start-files (expand-file-name dir) no-recursion))))


(defun my-site-start-ingest-file (file)
  "Ingest FILE into `org-library-of-babel'."
  (if my-site-start-logging-p
      (message "[my-site-start] Ingesting %s into library of babel." file))
  (if (string-match "org" (file-name-extension file))
      (org-babel-lob-ingest file)))


(defun my-site-start-ingest (file)
  "Ingest FILE, unless `my-site-start' loading is inhibited.

If `my-site-start-inhibit-p' is non-nil, just print diagnostics indicating
what would have been done."
  (if my-site-start-inhibit-p
      (message
       "[my-site-start] Would ingest %s but my-site-start is disabled" file)
    (my-site-start-ingest-file file)))

;;; Load files or tangle and load

(defun my-site-start (dir &optional no-recursion)
  "Add DIR to `load-path' and load files matching `my-site-start-file-name-regex'.

The optional second argument NO-RECURSION says to not traverse any directories.
Those other directories will also be prepended to `load-path'.

Files will be sorted according to the function pointed to by the variable
`my-site-start-load-order-function'.

See also `my-site-start-defer-file-p-function' for controlling deferred
loading of files.  The documentation for `my-site-start-do-deferred-loads'
contains further information about this feature.  If a file is determined to
belong in the deferred set, it will be loaded only later, from within the
`my-site-start-interactive-setup-hook' hook.

If the value of the variable `my-site-start-inhibit-p' is non-nil,
`my-site-start' will only report which files would have been loaded.
Changes to the `load-path' will also not be made, only reported."
  (interactive "D")
  (mapc #'my-site-start-load
        (my-site-start-split-deferred
         (funcall my-site-start-load-order-function
                  (my-site-start-files (expand-file-name dir) no-recursion))
         'my-site-start--deferred-load-files)))

(defun my-site-start-load-file (file)
  "Load FILE if it is an emacs-lisp library.
If it is an org file, tangle then load the FILE."
  (cond ((string-match "\\.org$" file)
         (if my-site-start-logging-p
             (message "[my-site-start] Tangling and loading %s" file))
         (org-babel-load-file file))
        ((string-match "\\.el[cn]?$" file)
         (if my-site-start-logging-p
             (message "[my-site-start] Loading %s" file))
         (load-file file))
        (t
         (message "unknown file %s" file))))


(defun my-site-start-load (file)
  "Load FILE, unless `my-site-start' loading is inhibited.

If `my-site-start-inhibit-p' is non-nil, just print diagnostics indicating
what would have been done."
  (unless my-site-start-inhibit-p
    (my-site-start-load-file file)))

(defun my-site-start-files (dir no-recursion)
  "Return files in DIR which are eligible for loading.

Obeys NO-RECURSION i.e. only scanning the current directory if non-nil,
otherwise descending into subdirectories.

DIR is also added to the front of `load-path' unless it is already on the
path \(or `my-site-start-inhibit-p' is non-nil, in which case only log
whether the path would have been added\).  If recursing, all traversed
directories will also be added to the path, under the same conditions.

DIR should be an absolute path name.

See `my-site-start-file-name-regex' for determining which files should be
loaded.

If both an `.el' and `.elc' or `.eln' version of a file exists, only the newer
of the two is returned."

  (if my-site-start-logging-p
      (message (if my-site-start-inhibit-p
                   (if (member dir load-path) "%s is already on load-path"
                     "Would add %s to load-path")
                 "Adding %s to load-path") dir))
  (add-to-list 'load-path dir)

  (let ((files (directory-files dir
                                'full-path nil
                                'dont-sort))
        (avoid-re
         (concat "\\(\\`\\|/\\)"
                 "\\("
                 "\\.\\.?"
                 "\\|"
                 my-site-start-avoid-dir-regex
                 "\\)\\'"))
        list file elc eln)
    (save-match-data
      (while files
        (setq file (pop files))
        (message "[debug] currently list is %s" list)
        (message "[debug] file is %s" file)
        (cond
         ((file-directory-p file)
          (message "[debug] is a directory")
          (if (string-match avoid-re file)
              (message "[debug] - it matches avoid regex %s" avoid-re))
          (or no-recursion
              (string-match avoid-re file)
              (setq list (append list (my-site-start-files file nil)))))

         ((string-match my-site-start-file-name-regex file)
          (message "[debug] is a matching file")
          (if (string-match "\\`\\(.*\\.el\\)[cn]?\\'" file)
              (progn
                (message "[debug] - matches for an emacs-lisp file")
                (setq file (match-string 1 file)
                      elc (concat file "c")
                      eln (concat file "n"))
                (cond
                 ((and (file-exists-p file)
                       (file-exists-p elc)
                       (file-newer-than-file-p elc file))
                  (setq file elc))
                 ((and (file-exists-p file)
                       (file-exists-p eln)
                       (file-newer-than-file-p eln file))
                  (setq file eln)))
                (message "[debug]  - Adding %s to list" file)
                (push file list)
            (message "[debug] - does not match for an emacs-lisp file")))
          (if (string-match "\\`.*\\.org\\'" file)
              (progn
                (message "[debug] - matches for an org file")
                (push file list))))
         (t
          (message "[debug] is not a matching file")))))
          list))

(defsubst my-site-start-split-filename (filename)
  "Split the FILENAME into numeric portion, name and extension."
  ;; Returns an alist of
  ;; ((order . <numeric portion>)
  ;; (base . <base name of file>)
  ;; (name . <base name without numbers>)
  ;; (extension . <file extension>))
  ;; for example: `76tacos.el'
  ;; '((order . 76)(base  . '76tacos')(name . 'tacos')(extension . 'el'))."

  (let ((filename (file-name-nondirectory filename))
        (basename (file-name-base filename))
        (pattern "\\([0-9][0-9]\\)\\(.*\\)"))
    (if (string-match pattern basename)
        `((order . ,(string-to-number (match-string 1 basename)))
          (name  . ,(match-string 2 basename))
          (base  . ,basename)
          (extension . ,(file-name-extension filename)))
      (error
       "\"%s\" does not look like a valid site-start file name" filename))))


(defun my-site-start-sort-load-order (list)
  "Return the file names in LIST sorted numerically by basename.

This function assumes file names adhere to the convention of having a leading
numeric prefix to decide the load order, and will fail if this is not the
case."
  (sort list
        (function
         (lambda (filea fileb)
           (save-match-data
             (let ((file-parts-a (my-site-start-split-filename filea))
                   (file-parts-b (my-site-start-split-filename fileb)))
               (if (= (alist-get 'order file-parts-a)
                      (alist-get 'order file-parts-b))
                   (string-lessp (alist-get 'name file-parts-a)
                                 (alist-get 'name file-parts-b))
                 (< (alist-get 'order file-parts-a)
                    (alist-get 'order file-parts-b)))))))))


;;; Deferral

(defun my-site-start-split-deferred (list variable)
  "Move deferred file names from LIST to VARIABLE, and return the rest.

Whether a file is to be deferred or not is determined by the function
pointed to by the variable `my-site-start-defer-file-p-function'."
  (let ((l '())
        f
        (d '())
        v)
    (while list
      (setq f (car list)
            list (cdr list) )
      (setq v (if (funcall my-site-start-defer-file-p-function f) 'd 'l))
      (set v (cons f (symbol-value v))) )
    (set variable (append (symbol-value variable) (reverse d)))
    (reverse l) ))

(defun my-site-start-do-deferred-loads ()
  "Load all files whose loading was deferred from `my-site-start'.

Load all files from the list `my-site-start--deferred-load-files'.
The value of `my-site-start--deferred-load-files' is then set to nil.

The default `my-site-start-interactive-setup-hook' calls this function.

By convention, features which are only useful for interactive use should
be deferred, which in practice means they will only be loaded when Emacs
is started for interactive use \(and not, for example, from within a script,
say, to batch compile some Lisp files\).

Furthermore, the default `my-site-start-defer-file-p' function encodes the
convention that file names with a numeric prefix larger than 99 will be
deferred.  See furthermore `my-site-start-defer-file-p-function' if you
wish to override this behavior."
  (mapc #'my-site-start-load my-site-start--deferred-load-files)
  (setq my-site-start--deferred-load-files nil))

(defun my-site-start-defer-file-p (file)
  "Return non-nil if FILE has a numeric prefix strictly bigger than 99.

This function is used as `my-site-start-defer-file-p-function' by default,
and implements the simple policy that a file name with a numeric prefix
larger than 99 names a file whose loading should be deferred."
  (save-match-data
    (string-match "\\`\\(.*/\\)?0*[1-9][0-9][0-9][^/]*\\'" file)))



;;; Hooks

(add-hook 'emacs-startup-hook
          #'(lambda nil (run-hooks 'my-site-start-interactive-setup-hook)))

(provide 'my-site-start)

;;; my-site-start.el ends here
