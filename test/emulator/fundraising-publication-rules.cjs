'use strict';
const assert = require('node:assert/strict');
const root = 'http://127.0.0.1:8080/v1/projects/demo-reresik/databases/(default)/documents';
const project = 'projects/demo-reresik/databases/(default)/documents';
const str = stringValue => ({stringValue});
const int = value => ({integerValue:String(value)});
const time = date => ({timestampValue:date.toISOString()});
const map = fields => ({mapValue:{fields}});
const list = values => ({arrayValue:{values}});
const req = (path,token,method='GET',body) => fetch(`${root}${path}`,{
  method,headers:{...(body&&{'Content-Type':'application/json'}),...(token&&{Authorization:`Bearer ${token}`})},
  ...(body&&{body:JSON.stringify(body)}),
});
async function expect(response,code,label) {
  assert.equal(response.status,code,`${label}: ${await response.text()}`);
}
async function account(label) {
  const response=await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key',{
    method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({email:`fund-publish-${label}-${Date.now()}@example.test`,password:'ReresikTest123!',returnSecureToken:true}),
  });
  assert.equal(response.status,200,await response.clone().text());
  return response.json();
}
async function adminToken(uid) {
  const now=Math.floor(Date.now()/1000), encode=value=>Buffer.from(JSON.stringify(value)).toString('base64url');
  const token=[encode({alg:'none',typ:'JWT'}),encode({iss:'test@example.test',
    aud:'https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit',
    uid,sub:'test@example.test',iat:now,exp:now+3600,claims:{admin:true}})].join('.')+'.';
  const response=await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=fake-api-key',{
    method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token,returnSecureToken:true})});
  assert.equal(response.status,200,await response.clone().text());
  return (await response.json()).idToken;
}
async function main() {
  const [owner,other]=await Promise.all([account('owner'),account('other')]);
  const reviewer=await account('reviewer');
  const reviewerToken=await adminToken(reviewer.localId);
  const reportId=`${owner.localId}_00000000000000000001`;
  const name=`${project}/reports/${reportId}`;
  const reportPath=`/reports/${reportId}`;
  const deadline=new Date(Date.now()+7*86400000);
  const report={uid:str(owner.localId),photoPath:str(`reports/${owner.localId}/${reportId}/before.jpg`),
    latitude:{doubleValue:-7.77},longitude:{doubleValue:110.38},accuracy:int(12),
    category:str('Plastik'),volume:str('Sedang'),description:str('Rahasia pemilik'),
    capturedAt:time(new Date()),status:str('Dilaporkan')};
  await expect(await req(':commit',owner.idToken,'POST',{writes:[{update:{name,fields:report},
    updateTransforms:[{fieldPath:'createdAt',setToServerValue:'REQUEST_TIME'}],
    currentDocument:{exists:false}}]}),200,'seed owner report');
  const action=map({kind:str('galang_dana'),deadlineAt:time(deadline),timeZone:str('WIB'),
    targetRupiah:int(12000),costBreakdown:list([map({description:str('Kantong'),amountRupiah:int(12000)})])});
  await expect(await req(`${reportPath}?updateMask.fieldPaths=status&updateMask.fieldPaths=action`,owner.idToken,'PATCH',
    {fields:{status:str('Aksi Berjalan'),action}}),200,'owner starts campaign');
  const id='Abcdefghij1234567890';
  const summary={deadlineAt:time(deadline),timeZone:str('WIB'),targetRupiah:int(12000),
    donatedRupiah:int(0),donationCount:int(0)};
  const listingPath=`/fundraisingListings/${id}`;
  const linkPath=`/fundraisingListingLinks/${id}`;
  const names={listing:`${project}${listingPath}`,link:`${project}${linkPath}`};
  const pointerWrite={update:{name,fields:{fundraisingListingId:str(id)}},
    updateMask:{fieldPaths:['fundraisingListingId']},
    updateTransforms:[{fieldPath:'fundraisingPublishedAt',setToServerValue:'REQUEST_TIME'}],
    currentDocument:{exists:true}};
  const linkWrite={update:{name:names.link,fields:{reportId:str(reportId)}},currentDocument:{exists:false}};
  const listingWrite=fields=>({update:{name:names.listing,fields},currentDocument:{exists:false}});
  const commit=(writes,token=owner.idToken)=>req(':commit',token,'POST',{writes});
  await expect(await commit([pointerWrite]),403,'pointer alone');
  await expect(await commit([linkWrite,listingWrite(summary)]),403,'listing without pointer');
  await expect(await commit([pointerWrite,linkWrite,listingWrite({...summary,description:str('bocor')})]),403,'extra public field');
  await expect(await commit([pointerWrite,linkWrite,listingWrite({...summary,targetRupiah:int(1)})]),403,'wrong target');
  await expect(await commit([pointerWrite,linkWrite,listingWrite(summary)],other.idToken),403,'foreign publish');
  await expect(await commit([pointerWrite,linkWrite,listingWrite(summary)]),200,'owner publishes atomically');
  const read=await req(listingPath,other.idToken);
  assert.equal(read.status,200,await read.clone().text());
  assert.deepEqual((await read.json()).fields,summary,'public summary only');
  await expect(await req(listingPath),403,'anonymous listing denied');
  await expect(await req(linkPath,other.idToken),403,'private link denied');
  await expect(await req(reportPath,other.idToken),403,'private report denied');
  const evidenceId='ZYXWVUTSRQ1234567890';
  const evidence=(capturedAt,attempt=evidenceId)=>map({
    photoPath:str(`reports/${owner.localId}/${reportId}/evidence/${attempt}/after.jpg`),
    capturedAt:time(capturedAt),
    distanceMeters:int(10),accuracyMeters:int(10)});
  const evidenceWrite=value=>({update:{name,fields:{status:str('Menunggu Verifikasi'),cleanupEvidence:value}},
    updateMask:{fieldPaths:['status','cleanupEvidence']},
    updateTransforms:[{fieldPath:'cleanupEvidence.submittedAt',setToServerValue:'REQUEST_TIME'}],
    currentDocument:{exists:true}});
  await expect(await commit([evidenceWrite(evidence(new Date(0)))]),403,'capture before publication denied');
  await expect(await commit([evidenceWrite(evidence(new Date()))],other.idToken),403,'foreign evidence denied');
  await expect(await commit([evidenceWrite(evidence(new Date()))]),200,'published campaign evidence accepted');
  assert.equal((await (await req(reportPath,owner.idToken)).json()).fields.status.stringValue,'Menunggu Verifikasi');
  const queued=await req(reportPath,other.idToken);
  await expect(queued,403,'non-admin cannot inspect awaiting campaign');
  const fakeReceipt=`${reportPath}/cleanupReviews/${evidenceId}`;
  await expect(await commit([{update:{name,fields:{status:str('Selesai')}},
    updateMask:{fieldPaths:['status']},currentDocument:{exists:true}}]),403,'owner cannot approve own evidence');
  await expect(await req(fakeReceipt,other.idToken),403,'non-admin cannot inspect review receipt');
  const adminQueue=await req(':runQuery',reviewerToken,'POST',{structuredQuery:{
    from:[{collectionId:'reports'}],where:{fieldFilter:{field:{fieldPath:'status'},op:'EQUAL',value:str('Menunggu Verifikasi')}},
    orderBy:[{field:{fieldPath:'cleanupEvidence.submittedAt'},direction:'ASCENDING'}],limit:21}});
  assert.equal(adminQueue.status,200,await adminQueue.clone().text());
  assert((await adminQueue.json()).some(row=>row.document?.name===name),'admin sees campaign in queue');
  const adminView=await req(reportPath,reviewerToken);
  assert.equal(adminView.status,200,await adminView.clone().text());
  const beforeReview=(await adminView.json()).fields.cleanupEvidence;
  const decisionWrite=(decision,status,note='')=>[
    {update:{name,fields:{status:str(status)}},updateMask:{fieldPaths:['status']},currentDocument:{exists:true}},
    {update:{name:`${name}/cleanupReviews/${evidenceId}`,fields:{
      evidence:beforeReview,decision:str(decision),note:str(note),adminUid:str(reviewer.localId)}},
      updateTransforms:[{fieldPath:'decidedAt',setToServerValue:'REQUEST_TIME'}],currentDocument:{exists:false}},
  ];
  const payoutPath=`${reportPath}/simulatedDisbursements/record`;
  const payoutName=`${project}${payoutPath}`;
  const payout=(tokenAmount,uid=reviewer.localId)=>({writes:[{
    update:{name:payoutName,fields:{amountRupiah:int(tokenAmount),adminUid:str(uid)}},
    updateTransforms:[{fieldPath:'createdAt',setToServerValue:'REQUEST_TIME'}],
    currentDocument:{exists:false}}]});
  await expect(await req(':commit',reviewerToken,'POST',payout(800)),403,'payout before review denied');
  await expect(await commit(decisionWrite('approved','Selesai'),other.idToken),403,'non-admin cannot approve campaign');
  await expect(await commit(decisionWrite('approved','Bukti Ditolak'),reviewerToken),403,'mismatched review status denied');
  await expect(await commit([pointerWrite,linkWrite,listingWrite(summary)]),403,'second publication denied');
  await expect(await req(`${listingPath}?updateMask.fieldPaths=targetRupiah`,owner.idToken,'PATCH',
    {fields:{targetRupiah:int(999)}}),403,'summary immutable');
  const query=await req(':runQuery',other.idToken,'POST',{structuredQuery:{from:[{collectionId:'fundraisingListings'}],
    where:{fieldFilter:{field:{fieldPath:'deadlineAt'},op:'GREATER_THAN',value:time(new Date())}},
    orderBy:[{field:{fieldPath:'deadlineAt'},direction:'ASCENDING'}],limit:20}});
  assert.equal(query.status,200,await query.clone().text());
  assert((await query.json()).some(result=>result.document?.name===names.listing),'discovery query finds listing');
  const donationPath=`${listingPath}/simulatedDonations/${other.localId}`;
  const donationName=`${project}${donationPath}`;
  const donation=amount=>({writes:[{update:{name:donationName,fields:{
    uid:str(other.localId),amountRupiah:int(amount)}},
    updateTransforms:[{fieldPath:'createdAt',setToServerValue:'REQUEST_TIME'}],
    currentDocument:{exists:false}}]});
  const historyPath=`/users/${other.localId}/simulatedDonationHistory/${id}`;
  const historyWrite=(uid,amount)=>({update:{name:`${project}/users/${uid}/simulatedDonationHistory/${id}`,
    fields:{amountRupiah:int(amount)}},
    updateTransforms:[{fieldPath:'createdAt',setToServerValue:'REQUEST_TIME'}],
    currentDocument:{exists:false}});
  const progressWrite=(total,count)=>({update:{name:names.listing,fields:{
    donatedRupiah:int(total),donationCount:int(count)}},
    updateMask:{fieldPaths:['donatedRupiah','donationCount']},currentDocument:{exists:true}});
  await expect(await req(':commit',other.idToken,'POST',donation(500)),403,'donation alone denied');
  await expect(await commit([progressWrite(500,1)],other.idToken),403,'progress alone denied');
  await expect(await commit([...donation(500).writes,progressWrite(500,1)],other.idToken),403,'history missing denied');
  await expect(await commit([historyWrite(other.localId,500)],other.idToken),403,'history alone denied');
  await expect(await req(':commit',other.idToken,'POST',donation(0)),403,'zero donation denied');
  await expect(await req(':commit',other.idToken,'POST',donation(12001)),403,'over target denied');
  await expect(await req(':commit',owner.idToken,'POST',donation(500)),403,'foreign donation denied');
  await expect(await commit([...donation(500).writes,progressWrite(499,1),historyWrite(other.localId,500)],other.idToken),403,'wrong progress denied');
  await expect(await commit([...donation(500).writes,progressWrite(500,1),historyWrite(other.localId,501)],other.idToken),403,'wrong history denied');
  await expect(await commit([...donation(500).writes,progressWrite(500,1),historyWrite(other.localId,500)],other.idToken),200,'donation progress and history atomic');
  const history=await req(historyPath,other.idToken);
  assert.equal(history.status,200,await history.clone().text());
  assert.equal((await history.json()).fields.amountRupiah.integerValue,'500');
  await expect(await req(historyPath,owner.idToken),403,'foreign history denied');
  const ownHistoryQuery=await req(`/users/${other.localId}:runQuery`,other.idToken,'POST',{
    structuredQuery:{from:[{collectionId:'simulatedDonationHistory'}],
      orderBy:[{field:{fieldPath:'createdAt'},direction:'DESCENDING'}],limit:20}});
  assert.equal(ownHistoryQuery.status,200,await ownHistoryQuery.clone().text());
  assert((await ownHistoryQuery.json()).some(result=>result.document?.name===`${project}${historyPath}`),
    'owner history list contains donation');
  const foreignHistoryQuery=await req(`/users/${other.localId}:runQuery`,owner.idToken,'POST',{
    structuredQuery:{from:[{collectionId:'simulatedDonationHistory'}],limit:20}});
  await expect(foreignHistoryQuery,403,'foreign history list denied');
  const donated=await req(donationPath,other.idToken);
  assert.equal(donated.status,200,await donated.clone().text());
  assert.equal((await donated.json()).fields.amountRupiah.integerValue,'500');
  const total=await req(listingPath,other.idToken);
  assert.equal(total.status,200,await total.clone().text());
  assert.equal((await total.json()).fields.donatedRupiah.integerValue,'500');
  const secondDonationPath=`${listingPath}/simulatedDonations/${owner.localId}`;
  const secondWrite={update:{name:`${project}${secondDonationPath}`,fields:{
    uid:str(owner.localId),amountRupiah:int(300)}},
    updateTransforms:[{fieldPath:'createdAt',setToServerValue:'REQUEST_TIME'}],
    currentDocument:{exists:false}};
  await expect(await commit([secondWrite,progressWrite(800,2),historyWrite(owner.localId,300)]),200,'second donor accumulates');
  const updated=await req(listingPath,owner.idToken);
  assert.equal(updated.status,200,await updated.clone().text());
  const updatedFields=(await updated.json()).fields;
  assert.equal(updatedFields.donatedRupiah.integerValue,'800');
  assert.equal(updatedFields.donationCount.integerValue,'2');
  assert(!JSON.stringify(updatedFields).includes(other.localId),'public progress has no donor id');
  await expect(await commit(decisionWrite('approved','Selesai'),reviewerToken),200,'admin approves campaign evidence atomically');
  const approved=(await (await req(reportPath,owner.idToken)).json()).fields;
  assert.equal(approved.status.stringValue,'Selesai');
  assert(!('simulatedDisbursement' in approved),'approval is not disbursement');
  await expect(await req(reportPath,reviewerToken),200,'admin reads completed campaign for payout');
  await expect(await req(reportPath,other.idToken),403,'donor cannot read completed campaign');
  await expect(await req(':commit',owner.idToken,'POST',payout(800,owner.localId)),403,'owner cannot record payout');
  await expect(await req(':commit',other.idToken,'POST',payout(800,other.localId)),403,'donor cannot record payout');
  await expect(await req(':commit',reviewerToken,'POST',payout(0)),403,'zero payout denied');
  await expect(await req(':commit',reviewerToken,'POST',payout(799)),403,'wrong amount denied');
  await expect(await req(':commit',reviewerToken,'POST',payout(800)),200,'admin records simulated payout');
  const payoutRead=await req(payoutPath,owner.idToken);
  assert.equal(payoutRead.status,200,await payoutRead.clone().text());
  assert.equal((await payoutRead.json()).fields.amountRupiah.integerValue,'800');
  await expect(await req(payoutPath,other.idToken),403,'donor cannot read payout');
  await expect(await req(':commit',reviewerToken,'POST',payout(800)),409,'duplicate payout denied');
  await expect(await commit(decisionWrite('approved','Selesai'),reviewerToken),403,'duplicate review denied');
  await expect(await req(donationPath,owner.idToken),403,'owner cannot read donor note');
  await expect(await req(':commit',other.idToken,'POST',donation(700)),403,'duplicate create denied');
  await expect(await req(`${donationPath}?updateMask.fieldPaths=amountRupiah`,other.idToken,'PATCH',
    {fields:{amountRupiah:int(700)}}),403,'donation immutable');
  console.log('Fundraising publication: owner atomic three-write, public minimal read/query, partial/forged/foreign/anonymous denied.');
}
main().catch(error=>{console.error(error);process.exitCode=1;});
