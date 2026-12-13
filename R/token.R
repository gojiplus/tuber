#' OAuth token storage and access
#'
#' The token lives in `options(google_token)` as an httr2 token, and the
#' client that minted it in `options(tuber.oauth_client)`, so an expired
#' token can be refreshed without asking the user to authenticate again.
#' Both are set by [yt_oauth()], and both are written to the cache file: an
#' access token lasts an hour, so a cached token without its client would be
#' useless in the next session.
#'
#' @name tuber-token
#' @keywords internal
NULL

.oauth_auth_url <- "https://accounts.google.com/o/oauth2/auth"
.oauth_token_url <- "https://oauth2.googleapis.com/token"

.oauth_scopes <- c(
  ssl = "https://www.googleapis.com/auth/youtube.force-ssl",
  basic = "https://www.googleapis.com/auth/youtube",
  own_account_readonly = "https://www.googleapis.com/auth/youtube.readonly",
  upload_and_manage_own_videos = "https://www.googleapis.com/auth/youtube.upload",
  channel_memberships =
    "https://www.googleapis.com/auth/youtube.channel-memberships.creator",
  partner = "https://www.googleapis.com/auth/youtubepartner",
  partner_audit = "https://www.googleapis.com/auth/youtubepartner-channel-audit"
)

.reauth_hint <- "Run `yt_oauth(reauth = TRUE)` to authenticate again."

#' Scopes Google granted with a token
#'
#' @param token An httr2 token. Google lists the scopes, separated by spaces, in
#'   the token response, and httr2 keeps them.
#' @return A character vector, or `NULL` when the token does not say.
#' @keywords internal
#' @noRd
.granted_scopes <- function(token) {
  if (is.null(token$scope)) NULL else strsplit(token$scope, " ", fixed = TRUE)[[1]]
}

#' Build the OAuth client for a set of app credentials
#'
#' @param app_id Client ID from Google Cloud Console
#' @param app_secret Client secret from Google Cloud Console
#' @return An httr2 OAuth client
#' @keywords internal
#' @noRd
.oauth_client <- function(app_id, app_secret) {
  oauth_client(
    id = app_id,
    secret = app_secret,
    token_url = .oauth_token_url,
    name = "tuber"
  )
}

#' Is this token expired, or close enough to it?
#'
#' A token that expires while the request is in flight is no more useful
#' than one that expired an hour ago, so the last minute counts as expired.
#'
#' @param token An httr2 token
#' @return Logical
#' @keywords internal
#' @noRd
.token_expired <- function(token) {
  expires_at <- token$expires_at
  if (is.null(expires_at)) {
    return(FALSE)
  }
  as.numeric(expires_at) - as.numeric(Sys.time()) < 60
}

#' Get a usable access token, refreshing it if it has expired
#'
#' @return The bearer token as a string
#' @keywords internal
#' @noRd
yt_access_token <- function() {
  yt_check_token()
  token <- getOption("google_token")

  if (.token_expired(token) && !is.null(token$refresh_token)) {
    client <- getOption("tuber.oauth_client")
    if (is.null(client)) {
      abort(
        c(
          "The access token has expired and cannot be refreshed.",
          i = .reauth_hint
        ),
        class = "tuber_token_expired"
      )
    }
    token <- tryCatch(
      oauth_flow_refresh(client, refresh_token = token$refresh_token),
      error = function(e) {
        abort(
          c(
            "Could not refresh the access token.",
            i = .reauth_hint
          ),
          parent = e,
          class = "tuber_token_refresh_failed"
        )
      }
    )
    options(google_token = token)
  }

  access <- token$access_token
  if (is.null(access) || !nzchar(access)) {
    abort(
      c(
        "The stored token carries no access token.",
        i = .reauth_hint
      ),
      class = "tuber_token_invalid"
    )
  }
  access
}

#' Read a saved token cache, if the file holds one this version understands
#'
#' The cache is a token together with the OAuth client that minted it.
#' Anything else, including the httr `Token2.0` that tuber 2.0.0 and earlier
#' stored, is reported plainly rather than failing later with something
#' obscure about a missing access token.
#'
#' @param path Path to the token file
#' @return A list with `token` and `client`, or NULL
#' @keywords internal
#' @noRd
.read_token_file <- function(path) {
  saved <- tryCatch(
    suppressWarnings(readRDS(path)),
    error = function(e) NULL
  )
  if (is.null(saved)) {
    return(NULL)
  }
  usable <- inherits(saved, "tuber_token_cache") &&
    inherits(saved$token, "httr2_token") &&
    inherits(saved$client, "httr2_oauth_client")
  if (usable) {
    .restrict_to_owner(path)
    return(saved)
  }

  inform(
    c(
      paste0("The token in ", path, " was created by an older version of tuber."),
      i = "It cannot be reused. Authenticating again; the new token replaces it."
    ),
    class = "tuber_token_legacy"
  )
  NULL
}

#' Save a token and its client without overwriting httr's shared cache
#'
#' `.httr-oauth` is httr's cache name, and every httr-based package in the
#' same working directory reads it expecting httr tokens. An httr2 token there
#' would break their authentication, so refuse rather than clobber. Any other
#' path is tuber's own and is overwritten freely.
#'
#' @param token An httr2 token
#' @param client The httr2 OAuth client that minted `token`
#' @param path Path to write to
#' @return Invisibly, the path
#' @keywords internal
#' @noRd
.save_token_file <- function(token, client, path) {
  if (identical(basename(path), ".httr-oauth")) {
    abort(
      c(
        paste0(path, " is httr's shared token cache, which other packages read."),
        i = "Refusing to overwrite it. Pass a different `token` path to `yt_oauth()`."
      ),
      class = "tuber_token_would_clobber"
    )
  }
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  # saveRDS() keeps an existing file's mode and gives a new one the umask's, so
  # both are set before the secret is written.
  .restrict_to_owner(path)
  umask <- Sys.umask("077")
  on.exit(Sys.umask(umask), add = TRUE)
  saveRDS(
    structure(list(token = token, client = client), class = "tuber_token_cache"),
    file = path
  )
  invisible(path)
}

#' Save a token, treating a failed save as survivable
#'
#' The token still works for this session, so a full disk is a warning. Refusing
#' to clobber httr's cache is deliberate and propagates. (tryCatch() matches its
#' *last* listed handler first, so an `error =` arm would swallow the specific
#' condition; hence the explicit test.)
#'
#' @inheritParams .save_token_file
#' @return NULL, invisibly.
#' @keywords internal
#' @noRd
.try_save_token <- function(token, client, path) {
  saved <- tryCatch(.save_token_file(token, client, path), error = function(e) e)
  if (inherits(saved, "tuber_token_would_clobber")) {
    stop(saved)
  }
  if (inherits(saved, "error")) {
    warn(
      c(
        paste0("Could not save the OAuth token to ", path, "."),
        i = "The token still works for this session."
      ),
      parent = saved,
      class = "tuber_token_save_error"
    )
  }
  invisible(NULL)
}

#' Make a token file readable by its owner only
#'
#' The file holds a refresh token and the client secret. Windows protects it
#' through the user profile's access list, which file modes do not change.
#'
#' @param path A file. Anything else, such as a directory passed by mistake, is
#'   left alone.
#' @return NULL, invisibly.
#' @keywords internal
#' @noRd
.restrict_to_owner <- function(path) {
  if (.Platform$OS.type != "unix" || !utils::file_test("-f", path)) {
    return(invisible(NULL))
  }
  open_to_others <- as.integer(file.mode(path) & as.octmode("077")) != 0L
  if (open_to_others && !isTRUE(Sys.chmod(path, "0600", use_umask = FALSE))) {
    warn(
      paste0("Other users may be able to read the OAuth token in ", path, "."),
      class = "tuber_token_exposed"
    )
  }
  invisible(NULL)
}
