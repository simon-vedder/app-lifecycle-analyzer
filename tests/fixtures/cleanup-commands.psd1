# The exact cleanup commands the report shows, and the write requests each one sends to Graph.
# The tests compare the text and then run it with the network cut off.
@{
  # What Graph answers when a command reads the app: one expired certificate, one to keep.
  KeyCredentials = '[{"keyId":"33333333-3333-3333-3333-333333333333","displayName":"CN=old","type":"AsymmetricX509Cert","usage":"Verify","startDateTime":"2024-01-01T00:00:00Z","endDateTime":"2025-01-01T00:00:00Z","customKeyIdentifier":"AAECAwQFBgcICQoLDA0ODxAREhM=","key":"b2xk"},{"keyId":"44444444-4444-4444-4444-444444444444","displayName":"CN=keep","type":"AsymmetricX509Cert","usage":"Verify","startDateTime":"2025-01-01T00:00:00Z","endDateTime":"2035-01-01T00:00:00Z","customKeyIdentifier":"AQIDBAUGBwgJCgsMDQ4PEBESExQ=","key":"a2VlcA=="}]'

  Cases          = @(
    @{
      Name    = 'one secret'
      Type    = 'Secret'
      KeyId   = @('11111111-1111-1111-1111-111111111111')
      Command = @'
# Remove 1 secret(s)
Remove-MgApplicationPassword -ApplicationId 'aaaaaaaa-0000-0000-0000-000000000001' -KeyId '11111111-1111-1111-1111-111111111111'
'@
      Sends   = @('POST /applications/aaaaaaaa-0000-0000-0000-000000000001/microsoft.graph.removePassword {"keyId":"11111111-1111-1111-1111-111111111111"}')
    }
    @{
      Name    = 'every expired secret'
      Type    = 'Secret'
      KeyId   = @('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222')
      Command = @'
# Remove 2 secret(s)
Remove-MgApplicationPassword -ApplicationId 'aaaaaaaa-0000-0000-0000-000000000001' -KeyId '11111111-1111-1111-1111-111111111111'
Remove-MgApplicationPassword -ApplicationId 'aaaaaaaa-0000-0000-0000-000000000001' -KeyId '22222222-2222-2222-2222-222222222222'
'@
      Sends   = @(
        'POST /applications/aaaaaaaa-0000-0000-0000-000000000001/microsoft.graph.removePassword {"keyId":"11111111-1111-1111-1111-111111111111"}'
        'POST /applications/aaaaaaaa-0000-0000-0000-000000000001/microsoft.graph.removePassword {"keyId":"22222222-2222-2222-2222-222222222222"}'
      )
    }
    @{
      Name    = 'one certificate, one stays'
      Type    = 'Certificate'
      KeyId   = @('33333333-3333-3333-3333-333333333333')
      Command = @'
# Remove 1 certificate(s) and keep the others
& {
  $app = Get-MgApplication -ApplicationId 'aaaaaaaa-0000-0000-0000-000000000001' -Property KeyCredentials -ErrorAction Stop
  $keep = @($app.KeyCredentials | Where-Object KeyId -NotIn '33333333-3333-3333-3333-333333333333')
  Update-MgApplication -ApplicationId 'aaaaaaaa-0000-0000-0000-000000000001' -KeyCredentials $keep
}
'@
      Sends   = @('PATCH /applications/aaaaaaaa-0000-0000-0000-000000000001 {"keyCredentials":[{"customKeyIdentifier":"AQIDBAUGBwgJCgsMDQ4PEBESExQ=","displayName":"CN=keep","endDateTime":"2035-01-01T00:00:00Z","key":"a2VlcA==","keyId":"44444444-4444-4444-4444-444444444444","startDateTime":"2025-01-01T00:00:00Z","type":"AsymmetricX509Cert","usage":"Verify"}]}')
    }
    @{
      Name    = 'every certificate of the app'
      Type    = 'Certificate'
      KeyId   = @('33333333-3333-3333-3333-333333333333', '44444444-4444-4444-4444-444444444444')
      Command = @'
# Remove 2 certificate(s) and keep the others
& {
  $app = Get-MgApplication -ApplicationId 'aaaaaaaa-0000-0000-0000-000000000001' -Property KeyCredentials -ErrorAction Stop
  $keep = @($app.KeyCredentials | Where-Object KeyId -NotIn '33333333-3333-3333-3333-333333333333', '44444444-4444-4444-4444-444444444444')
  Update-MgApplication -ApplicationId 'aaaaaaaa-0000-0000-0000-000000000001' -KeyCredentials $keep
}
'@
      Sends   = @('PATCH /applications/aaaaaaaa-0000-0000-0000-000000000001 {"keyCredentials":[]}')
    }
    @{
      Name    = 'the whole app registration'
      Type    = 'Application'
      KeyId   = @()
      Command = @'
# Delete the app registration. It can be restored for 30 days.
Remove-MgApplication -ApplicationId 'aaaaaaaa-0000-0000-0000-000000000001'
'@
      Sends   = @('DELETE /applications/aaaaaaaa-0000-0000-0000-000000000001')
    }
  )
}
