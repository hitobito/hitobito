#  Copyright (c) 2012-2017, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# show alert if ajax requests fail, unless the failed response is JavaScript (e.g. validation errors
# rendered with format.js). jQuery 3 does not evaluate failed responses, so they are evaluated here
# with indirect eval, which scopes top-level const declarations per response.
$(document).on('ajax:error', (event, xhr, status, error) ->
  if xhr?.getResponseHeader('Content-Type')?.match(/javascript/)
    window.eval(xhr.responseText)
  else
    alert('Sorry, something went wrong\n(' + error + ')'))

