#' Set up Authorization
#'
#' The function reuses the cached token when it belongs to the requested app and
#' carries the requested scope. Otherwise, it opens the system browser, asks
#' Google to authorize the application, and replaces the cached token. By
#' default, tokens are stored in the user's R cache directory rather than the
#' project directory. To switch between apps or scopes without signing in each
#' time, give each its own `token` path.
#'
#' The cache file holds the token together with the OAuth client, including
#' the client secret, because an access token lasts an hour and can only be
#' refreshed by the client that minted it. Treat the file as a credential.
#' On macOS and Linux, tuber makes it readable by you alone, including a file
#' saved by an earlier version.
#' @param app_id client id. Required the first time; optional once a token is
#' cached.
#' @param app_secret client secret. Required the first time; optional once a
#' token is cached.
#' @param scope Character. \code{ssl}, \code{basic},
#' \code{own_account_readonly}, \code{upload_and_manage_own_videos},
#' \code{channel_memberships}, \code{partner}, and \code{partner_audit}.
#' \code{ssl} and \code{basic} are basically interchangeable. The default,
#' `NULL`, accepts whatever scope the cached token carries, and asks for
#' \code{ssl} when there is no token to go by.
#' @param token Path to the token cache. The default is
#' `file.path(tools::R_user_dir("tuber", "cache"), "oauth-token.rds")`.
#' @param reauth If `TRUE`, ignore the cached token and sign in again. Use it
#' when Google has revoked or expired the token.
#' @param \dots Additional arguments passed to
#'   \code{\link[httr2]{oauth_flow_auth_code}}
#'
#' @return The OAuth token, invisibly. The function also sets the
#' `google_token` option and saves the token at `token`.
#'
#' @export
#'
#' @references \url{https://developers.google.com/youtube/v3/docs/}
#' @references \url{https://developers.google.com/youtube/v3/guides/auth/client-side-web-apps}
#' for different scopes
#'
#' @examples
#'  \dontrun{
#' yt_oauth(
#'   "YOUR-CLIENT-ID.apps.googleusercontent.com",
#'   "YOUR-CLIENT-SECRET"
#' )
#' yt_oauth(reauth = TRUE)
#' }

yt_oauth <- function(
  app_id = NULL,
  app_secret = NULL,
  scope = NULL,
  token = file.path(tools::R_user_dir("tuber", "cache"), "oauth-token.rds"),
  reauth = FALSE,
  ...
) {
  if (!is.null(app_id)) {
    assert_character(app_id, len = 1, min.chars = 1, .var.name = "app_id")
  }
  if (!is.null(app_secret)) {
    assert_character(app_secret, len = 1, min.chars = 1, .var.name = "app_secret")
  }
  if (!is.null(scope)) {
    assert_choice(scope, names(.oauth_scopes), .var.name = "scope")
  }
  assert_character(token, len = 1, min.chars = 1, .var.name = "token")
  assert_flag(reauth, .var.name = "reauth")

  cached <- if (file.exists(token)) .read_token_file(token)
  same_app <- !is.null(cached) && (is.null(app_id) || identical(app_id, cached$client$id))
  app_id <- app_id %||% cached$client$id
  client <- if (!is.null(app_id) && !is.null(app_secret)) {
    .oauth_client(app_id, app_secret)
  } else if (same_app && is.null(app_secret)) {
    cached$client
  }
  if (is.null(client)) {
    abort(
      c(
        "`app_id` and `app_secret` are required for new authentication.",
        i = "Create OAuth credentials at https://console.cloud.google.com/apis/credentials"
      ),
      have_token_file = file.exists(token),
      class = "tuber_oauth_credentials_required"
    )
  }

  granted <- if (same_app) .granted_scopes(cached$token)
  wanted <- if (!is.null(scope)) .oauth_scopes[[scope]]
  stale <- if (is.null(cached)) {
    NULL
  } else if (reauth) {
    "You asked to sign in again."
  } else if (!same_app) {
    "The cached token belongs to a different OAuth app."
  } else if (!is.null(wanted) && !wanted %in% granted) {
    paste0("The cached token does not carry the \"", scope, "\" scope.")
  }

  if (!is.null(cached) && is.null(stale)) {
    google_token <- cached$token
    if (!identical(client$secret, cached$client$secret)) {
      .try_save_token(google_token, client, token)
    }
  } else {
    if (!is.null(stale)) {
      inform(
        c(stale, i = paste0("The new token will replace the one in ", token, ".")),
        class = "tuber_token_replaced"
      )
    }
    google_token <- oauth_flow_auth_code(
      client,
      auth_url = .oauth_auth_url,
      scope = wanted %||% granted %||% .oauth_scopes[["ssl"]],
      ...
    )
    .try_save_token(google_token, client, token)
  }

  options(google_token = google_token, tuber.oauth_client = client)
  invisible(google_token)
}
